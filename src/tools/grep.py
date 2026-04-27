import os
import subprocess
from typing import Dict, Any, Optional, List

from langchain_core.tools import tool

from .common import (
    get_dir_name,
    get_container_info,
    create_tool_response,
    truncate_output
)

MAX_MATCHES = 500
MAX_TOTAL_CHARS = 20000
MIN_LINE_LENGTH = 40
from ..logging_manager import LoggerManager

logger = LoggerManager().logger


@tool("Grep")
def grep(
        pattern: str,
        path: Optional[str] = None,
        include: Optional[str] = None
) -> Dict[str, Any]:
    """
    Searches for a regular expression pattern within the content of files in a specified directory (or current working directory).
    Can filter files by a glob pattern. Returns the lines containing matches, along with their file paths and line numbers.
    Total results limited to 500 matches.

    Args:
        pattern (str): The extended regular expression pattern to search for within file contents. (e.g. 'def\\s+my_func', 'my_func\\(', 'class\\s+MyClass')
        path (str, optional): Optional: The absolute path to the directory to search within. If omitted, searches the current working directory.
        include (str, optional): Optional: A glob pattern to filter which files are searched (e.g., '*.js', '*.{ts,tsx}', 'src/**'). If omitted, searches all files (respecting potential global ignores).

    Returns:
        dict: A dictionary with status and execution results:
            - status: "success" or "failure"
            - data: Search results with file paths, line numbers, and matching content
            - error_message: Error description if search fails
            - output_truncated: Boolean indicating if output was truncated
    """
    try:
        # Validate working directory
        search_path = path if path is not None else str(get_dir_name())

        # Get container info if available
        container_info = get_container_info()

        if container_info:
            # For Docker environment, we need to check path existence within the container
            from ..docker_container_manager import get_docker_manager
            docker_manager = get_docker_manager()

            # Check if path exists in container
            check_path_cmd = f"if [ -e '{search_path}' ]; then echo 'exists'; else echo 'not_exists'; fi"
            path_result = docker_manager.execute_command(container_info, check_path_cmd)

            if path_result["status"] != "success" or path_result["data"].get("stdout", "").strip() != "exists":
                return create_tool_response(
                    success=False,
                    error_msg=f"Search path does not exist in container: {search_path}"
                )

            # Check if path is a file or directory in container
            check_type_cmd = f"if [ -d '{search_path}' ] || [ -f '{search_path}' ]; then echo 'valid'; else echo 'invalid'; fi"
            type_result = docker_manager.execute_command(container_info, check_type_cmd)

            if type_result["status"] != "success" or type_result["data"].get("stdout", "").strip() != "valid":
                return create_tool_response(
                    success=False,
                    error_msg=f"Search path is neither a file nor directory in container: {search_path}"
                )
        else:
            # For local environment
            if not os.path.exists(search_path):
                return create_tool_response(
                    success=False,
                    error_msg=f"Search path does not exist: {search_path}"
                )

            if not os.path.isdir(search_path) and not os.path.isfile(search_path):
                return create_tool_response(
                    success=False,
                    error_msg=f"Search path is neither a file nor directory: {search_path}"
                )

        # Build grep command
        command = _build_grep_command(pattern, search_path, include)

        # Convert to shell command string using shlex.join for proper quoting
        import shlex
        shell_command = shlex.join(command)

        # Execute command based on environment
        if container_info:
            # Docker execution
            from ..docker_container_manager import get_docker_manager
            docker_manager = get_docker_manager()

            result = docker_manager.execute_command(container_info, shell_command)

            if result["data"]:
                stdout = result["data"].get("stdout", "")
                stderr = result["data"].get("stderr", "")
                return_code = result["data"].get("return_code", 0)

                # grep returns 1 when no matches found, which is not an error
                if return_code not in [0, 1]:
                    return create_tool_response(
                        success=False,
                        error_msg=f"grep command failed with return code {return_code}: {stderr}"
                    )

                # Process results
                return _process_grep_output(stdout, stderr, return_code, pattern, path, include)
            else:
                return create_tool_response(
                    success=False,
                    error_msg=result.get("error_message", "Command execution failed")
                )
        else:
            # Local execution - use shell string for subprocess
            try:
                # Convert command list to shell string for local execution
                import shlex
                shell_command = shlex.join(command)

                process = subprocess.Popen(
                    shell_command,
                    shell=True,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True,
                    cwd=get_dir_name()
                )

                stdout, stderr = process.communicate(timeout=120)  # 2 minute timeout
                return_code = process.returncode

                # grep returns 1 when no matches found, which is not an error
                if return_code not in [0, 1]:
                    return create_tool_response(
                        success=False,
                        error_msg=f"grep command failed with return code {return_code}: {stderr}"
                    )

                return _process_grep_output(stdout, stderr, return_code, pattern, path, include)

            except subprocess.TimeoutExpired:
                process.kill()
                return create_tool_response(
                    success=False,
                    error_msg="grep command timed out after 120 seconds"
                )

    except Exception as e:
        return create_tool_response(
            success=False,
            error_msg=f"Error executing grep search: {str(e)}"
        )


def _build_grep_command(pattern: str, search_path: str, include: Optional[str]) -> List[str]:
    """
    Build grep command with common options.

    Args:
        pattern (str): Regex pattern to search for
        search_path (str): Path to search in
        include (str, optional): File pattern to include

    Returns:
        list: Grep command as list of strings
    """
    cmd = ["grep", "-rn", "-E", "--ignore-case", pattern, search_path]

    # Add file filtering if specified
    if include:
        # Normalize the include pattern for grep compatibility
        # grep's --include doesn't support ** globbing, so we need to convert:
        # - "**/*.py" -> "*.py"
        # - "src/**/*.py" -> "*.py"
        normalized_include = include
        if "**" in normalized_include:
            import re
            match = re.search(r'\*\*[/\\]?(\*\.[^/\\]+)$', normalized_include)
            if match:
                normalized_include = match.group(1)
            else:
                normalized_include = normalized_include.replace("**/", "").replace("**\\", "")

        if normalized_include.startswith("*."):
            ext = normalized_include[1:]
            cmd.extend(["--include", f"*{ext}"])
        else:
            cmd.extend(["--include", normalized_include])

    # Add common excludes
    cmd.extend([
        "--exclude-dir=.git",
        "--exclude=*.log",
        "--exclude=*.tmp"
    ])

    return cmd


def _parse_grep_output(output: str, base_path: str) -> list:
    """
    Parse grep output into structured format.

    Args:
        output (str): Raw output from grep
        base_path (str): Base path for resolving relative paths

    Returns:
        list: List of match dictionaries with filePath, lineNumber, and line
    """
    results = []
    if not output:
        return results

    lines = output.split('\n')

    for line in lines:
        if not line.strip():
            continue

        # Parse grep output format:
        # - filepath:linenumber:content (when searching a directory)
        # - linenumber:content (when searching a single file directly)
        #
        # We use split(':', 1) to avoid issues with colons in the content.
        # Then we determine if it's a file search or directory search based
        # on whether the first part is a line number (digits only).
        parts = line.split(':', 1)

        if len(parts) != 2:
            continue

        first_part, remaining = parts

        # Check if first part is a line number (file search)
        if first_part.isdigit():
            # File search: "linenumber:content"
            line_number_str = first_part
            line_content = remaining
            file_path_raw = base_path
            file_key = os.path.basename(file_path_raw)
        else:
            # Directory search: "filepath:linenumber:content"
            file_path_raw = first_part
            # remaining is "linenumber:content" - split again to get line number
            if ':' in remaining:
                line_number_str, line_content = remaining.split(':', 1)
            else:
                # This shouldn't happen in normal grep output, but handle it
                continue

            # Make path relative to base_path for consistency
            if os.path.isabs(file_path_raw):
                try:
                    file_key = os.path.relpath(file_path_raw, base_path)
                except ValueError:
                    # If paths are on different drives (Windows), use basename
                    file_key = os.path.basename(file_path_raw)
            else:
                file_key = file_path_raw

            file_key = file_key or os.path.basename(file_path_raw)

        try:
            line_number = int(line_number_str)
            results.append({
                "filePath": file_key,
                "lineNumber": line_number,
                "line": line_content
            })
        except ValueError:
            # Skip lines with invalid line numbers
            continue

    return results


def _format_matches(matches: list, pattern: str, path: Optional[str], include: Optional[str],
                    was_truncated: bool) -> str:
    """
    Format parsed matches into result string.

    Args:
        matches: List of match dicts with filePath, lineNumber, line
        pattern: Search pattern
        path: Search path
        include: Include filter
        was_truncated: Whether matches were truncated

    Returns:
        str: Formatted result string
    """
    # Group matches by file
    matches_by_file = {}
    for match in matches:
        file_key = match["filePath"]
        if file_key not in matches_by_file:
            matches_by_file[file_key] = []
        matches_by_file[file_key].append(match)

    # Sort matches by line number within each file
    for file_path in matches_by_file:
        matches_by_file[file_path].sort(key=lambda x: x["lineNumber"])

    # Build result string
    match_count = len(matches)
    match_term = "match" if match_count == 1 else "matches"
    include_desc = f' (filter: "{include}")' if include else ""
    path_desc = f'in path "{path}"' if path else "in the workspace directory"

    result_str = f"Found {match_count} {match_term} for pattern \"{pattern}\" {path_desc}{include_desc}"

    if was_truncated:
        result_str += f" (results limited to {MAX_MATCHES} matches)"

    result_str += ":\n---\n"

    # Dynamically calculate max line length based on match count to keep total under MAX_TOTAL_CHARS
    # Each line needs ~10 chars for "L{lineNumber}: " prefix and "\n" suffix
    max_line_length = max(MIN_LINE_LENGTH, (MAX_TOTAL_CHARS - match_count * 15) // match_count)

    for file_path, file_matches in matches_by_file.items():
        result_str += f"File: {file_path}\n"
        for match in file_matches:
            trimmed_line = match["line"].strip()
            # Truncate long lines to prevent context overflow
            if len(trimmed_line) > max_line_length:
                omitted = len(trimmed_line) - max_line_length
                trimmed_line = trimmed_line[:max_line_length] + f"... [{omitted} chars omitted]"
            result_str += f"L{match['lineNumber']}: {trimmed_line}\n"
        result_str += "---\n"

    return result_str


def _process_grep_output(stdout: str, stderr: str, return_code: int, pattern: str, path: Optional[str],
                         include: Optional[str]) -> Dict[str, Any]:
    """
    Process grep output, parse and truncate by match count.

    Args:
        stdout: Standard output from grep
        stderr: Standard error from grep
        return_code: grep return code
        pattern: Search pattern
        path: Search path
        include: Include filter

    Returns:
        dict: Tool response
    """
    # grep returns 0 for matches found, 1 for no matches, >1 for errors
    if return_code not in [0, 1]:
        return create_tool_response(
            success=False,
            error_msg=f"grep command failed with return code {return_code}: {stderr}"
        )

    if not stdout.strip():
        include_desc = f' (filter: "{include}")' if include else ""
        path_desc = f'in path "{path}"' if path else "in the workspace directory"
        return create_tool_response(
            success=True,
            data=f'No matches found for pattern "{pattern}" {path_desc}{include_desc}.',
        )

    # Parse grep output
    search_path = path if path is not None else str(get_dir_name())
    matches = _parse_grep_output(stdout, search_path)

    # Truncate by match count
    was_truncated = False
    if len(matches) > MAX_MATCHES:
        matches = matches[:MAX_MATCHES]
        was_truncated = True

    # Format results
    result_str = _format_matches(matches, pattern, path, include, was_truncated)

    return create_tool_response(
        success=True,
        data=result_str.strip(),
        output_truncated=was_truncated,
    )