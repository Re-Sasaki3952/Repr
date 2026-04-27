import glob as glob_module
import os
from typing import Dict, Any, Optional, List

import pathspec
from langchain_core.tools import tool

from .common import (
    get_dir_name,
    get_container_info,
    truncate_output,
    create_tool_response
)
from ..logging_manager import LoggerManager

logger = LoggerManager().logger


def load_ignore_patterns(ignore_file_path: str) -> List[str]:
    """
    Load ignore patterns from a file (.gitignore)
    
    Args:
        ignore_file_path (str): Path to the ignore file
        
    Returns:
        List[str]: List of ignore patterns
    """
    patterns = []
    if os.path.exists(ignore_file_path):
        try:
            with open(ignore_file_path, 'r', encoding='utf-8') as f:
                for line in f:
                    line = line.strip()
                    # Skip empty lines and comments
                    if line and not line.startswith('#'):
                        patterns.append(line)
        except Exception as e:
            logger.warning(f"Error reading {ignore_file_path}: {e}")
    return patterns


def is_path_ignored(path: str, spec: pathspec.PathSpec) -> bool:
    """
    Check if a path is ignored by the provided pathspec
    
    Args:
        path (str): Path to check
        spec (pathspec.PathSpec): PathSpec object with ignore patterns
        
    Returns:
        bool: True if path is ignored, False otherwise
    """
    if spec:
        return spec.match_file(path)
    return False


def sort_file_entries(entries: List[str], target_dir: str) -> List[str]:
    """
    Sorts file entries based on recency and then alphabetically.
    Recent files (modified within 24 hours) are listed first, newest to oldest.
    Older files are listed after recent ones, sorted alphabetically by path.
    
    Args:
        entries (List[str]): List of file paths
        target_dir (str): Target directory for relative path calculation
        
    Returns:
        List[str]: Sorted list of file paths
    """
    # Get modification times for all entries
    one_day_in_ms = 24 * 60 * 60 * 1000
    import time
    now_timestamp = int(round(time.time() * 1000))

    recent_files = []
    old_files = []

    for entry in entries:
        try:
            mtime = int(round(os.path.getmtime(entry) * 1000))
            is_recent = (now_timestamp - mtime) < one_day_in_ms

            # Convert to relative path for sorting
            relative_path = os.path.relpath(entry, target_dir)

            if is_recent:
                recent_files.append((entry, mtime, relative_path))
            else:
                old_files.append((entry, relative_path))
        except OSError:
            # If we can't get modification time, treat as old file
            relative_path = os.path.relpath(entry, target_dir)
            old_files.append((entry, relative_path))

    # Sort recent files by modification time (newest first)
    recent_files.sort(key=lambda x: x[1], reverse=True)

    # Sort old files alphabetically by relative path
    old_files.sort(key=lambda x: x[1])

    # Combine results
    sorted_entries = [entry[0] for entry in recent_files] + [entry[0] for entry in old_files]
    return sorted_entries


@tool("Glob")
def glob(pattern: str,
         path: Optional[str] = None,
         case_sensitive: Optional[bool] = False) -> Dict[str, Any]:
    """
    Efficiently finds files matching specific glob patterns (e.g., `src/**/*.ts`, `**/*.md`), 
    returning absolute paths sorted by modification time (newest first). Ideal for quickly 
    locating files based on their name or path structure, especially in large codebases.

    Args:
        pattern (str): The glob pattern to match against (e.g., '**/*.py', 'docs/*.md').
        path (str, optional): Optional: The absolute path to the directory to search within. 
                             If omitted, searches the root directory.
        case_sensitive (bool, optional): Optional: Whether the search should be case-sensitive. 
                                        Defaults to false.

    Returns:
        dict: A dictionary with status and execution results:
            - status: "success" or "failure"
            - data: Matching file paths sorted by modification time if successful
            - error_message: Error description if search fails
            - output_truncated: Boolean indicating if output was truncated due to character limit
            - truncation_info: Information about truncation (only present if output_truncated is True)
    """
    try:
        # Use provided path or default to current working directory
        search_path = path if path is not None else str(get_dir_name())
        target_dir = str(get_dir_name())

        # Validate working directory
        # Check if we're in a Docker container environment
        container_info = get_container_info()
        if container_info:
            # For Docker environment, we need to check path existence within the container
            from ..docker_container_manager import get_docker_manager
            docker_manager = get_docker_manager()

            # Check if search path exists in container
            check_path_cmd = f"if [ -e '{search_path}' ]; then echo 'exists'; else echo 'not_exists'; fi"
            path_result = docker_manager.execute_command(container_info, check_path_cmd)

            if path_result["status"] != "success" or path_result["data"].get("stdout", "").strip() != "exists":
                return create_tool_response(
                    success=False,
                    data=[],
                    error_msg=f"Search path does not exist in container: {search_path}"
                )

            # Check if path is a directory in container
            check_type_cmd = f"if [ -d '{search_path}' ]; then echo 'valid'; else echo 'invalid'; fi"
            type_result = docker_manager.execute_command(container_info, check_type_cmd)

            if type_result["status"] != "success" or type_result["data"].get("stdout", "").strip() != "valid":
                return create_tool_response(
                    success=False,
                    data=[],
                    error_msg=f"Search path is not a directory in container: {search_path}"
                )
        else:
            # For local environment
            if not os.path.exists(search_path):
                return create_tool_response(
                    success=False,
                    data=[],
                    error_msg=f"Search directory does not exist: {search_path}"
                )

            if not os.path.isdir(search_path):
                return create_tool_response(
                    success=False,
                    data=[],
                    error_msg=f"Search path is not a directory: {search_path}"
                )

        # Check if Docker container mode is enabled
        container_info = get_container_info()
        if container_info:
            # Docker execution - use find command to simulate glob functionality
            from ..docker_container_manager import get_docker_manager
            docker_manager = get_docker_manager()

            # Convert glob pattern to find command
            # Handle common glob patterns like **/*.py, *.js, etc.
            if pattern.startswith("**/"):
                # Recursive pattern like **/*.py
                file_pattern = pattern[3:]  # Remove **/ prefix
                find_command = f"find {search_path} -type f -name '{file_pattern}' 2>/dev/null"
            elif "/" in pattern:
                # Path with directory like src/*.py
                find_command = f"find {search_path} -path '{pattern}' -type f 2>/dev/null"
            else:
                # Simple pattern like *.py
                find_command = f"find {search_path} -type f -name '{pattern}' 2>/dev/null"

            # Add sorting by modification time (most recent first)
            find_command += " | xargs ls -t 2>/dev/null"

            def _wrap_in_shell(cmd: str) -> str:
                return f"/bin/sh -c \"{cmd}\""

            result = docker_manager.execute_command(container_info, _wrap_in_shell(find_command))

            if result["data"]:
                stdout = result["data"].get("stdout", "")
                file_matches = [line.strip() for line in stdout.split('\n') if line.strip()]

                # Convert result to string and apply truncation
                result_str = "\n".join(file_matches)

                if len(result_str) > 5000:
                    truncated_str, _, was_truncated = truncate_output(result_str, "", 5000)
                    if was_truncated:
                        return create_tool_response(
                            success=True,
                            data=truncated_str,
                            output_truncated=True,
                            truncation_info=f"Output truncated - showing partial results from {len(file_matches)} total matches"
                        )

                return create_tool_response(
                    success=True,
                    data=result_str,
                    output_truncated=False
                )
            else:
                return create_tool_response(
                    success=False,
                    data=[],
                    error_msg=f"Glob execution failed: {result.get('error_message', 'Unknown error')}"
                )

        # Local execution
        # Build full pattern path
        if os.path.isabs(pattern):
            # If pattern is absolute, use it directly
            full_pattern = pattern
        else:
            # If pattern is relative, join with search path
            full_pattern = os.path.join(search_path, pattern)

        # Execute glob search
        matches = glob_module.glob(full_pattern, recursive=True)

        # Filter out directories, keep only files
        file_matches = [match for match in matches if os.path.isfile(match)]

        # Apply case sensitivity
        if not case_sensitive:
            # For case-insensitive search, we need to do additional filtering
            pattern_lower = pattern.lower()
            filtered_matches = []
            for match in file_matches:
                if pattern_lower in match.lower() or glob_module.fnmatch.fnmatch(match.lower(), pattern.lower()):
                    filtered_matches.append(match)
            file_matches = filtered_matches

        # Sort by modification time and recency (most recently modified first)
        sorted_matches = sort_file_entries(file_matches, target_dir)

        # Convert to absolute paths for consistency
        absolute_matches = [os.path.abspath(match) for match in sorted_matches]

        # Prepare result message
        file_count = len(absolute_matches)
        result_lines = []

        result_lines.append(f"Found {file_count} file(s) matching \"{pattern}\"")
        result_lines.append(f"within {search_path}")
        result_lines.append("sorted by modification time (newest first):")

        # Add file paths
        for match in absolute_matches:
            result_lines.append(match)

        result_str = "\n".join(result_lines)

        # Apply character truncation limit
        if len(result_str) > 5000:
            truncated_str, _, was_truncated = truncate_output(result_str, "", 5000)
            if was_truncated:
                return create_tool_response(
                    success=True,
                    data=truncated_str,
                    output_truncated=True,
                    truncation_info=f"Output truncated - showing {len(absolute_matches)} of {len(file_matches)} total matches"
                )

        return create_tool_response(
            success=True,
            data=result_str,
            output_truncated=False
        )

    except Exception as e:
        return create_tool_response(
            success=False,
            data=[],
            error_msg=f"Error executing glob pattern '{pattern}': {str(e)}"
        )
