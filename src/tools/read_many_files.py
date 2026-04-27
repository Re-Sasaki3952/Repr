import glob as glob_module
import os
from typing import Dict, Any, List, Optional

from langchain_core.tools import tool

from .common import (
    get_dir_name,
    get_container_info,
    truncate_output,
    create_tool_response
)
from .read_file import read_file
from ..logging_manager import LoggerManager

logger = LoggerManager().logger


def get_default_excludes() -> List[str]:
    """
    Creates the default exclusion patterns.
    
    Returns:
        List[str]: List of default exclusion patterns
    """
    return [
        "**/node_modules/**",
        "**/__pycache__/**",
        "**/.git/**",
        "**/.venv/**",
        "**/venv/**",
        "**/dist/**",
        "**/build/**",
        "**/*.log",
        "**/*.lock",
        "**/*.tmp",
        "**/*.temp",
        "**/package-lock.json",
        "**/yarn.lock",
        "**/pnpm-lock.yaml",
        "**/Gemfile.lock",
        "**/Cargo.lock",
        "**/go.sum",
        "**/poetry.lock",
    ]


def filter_files_with_ignore_patterns(file_paths: List[str],
                                      exclude_patterns: List[str],
                                      target_dir: str) -> List[str]:
    """
    Filter files based on ignore patterns.
    
    Args:
        file_paths: List of file paths to filter
        exclude_patterns: List of patterns to exclude
        target_dir: Target directory for relative path calculation
        
    Returns:
        List[str]: Filtered list of file paths
    """
    if not exclude_patterns:
        return file_paths

    try:
        import pathspec
        ignore_spec = pathspec.PathSpec.from_lines('gitwildmatch', exclude_patterns)

        filtered_files = []
        for file_path in file_paths:
            relative_path = os.path.relpath(file_path, target_dir)
            if not ignore_spec.match_file(relative_path):
                filtered_files.append(file_path)

        return filtered_files
    except ImportError:
        # If pathspec is not available, do basic filtering
        filtered_files = []
        for file_path in file_paths:
            should_exclude = False
            for pattern in exclude_patterns:
                if pattern in file_path or file_path.endswith(pattern):
                    should_exclude = True
                    break
            if not should_exclude:
                filtered_files.append(file_path)
        return filtered_files


@tool("ReadManyFiles")
def read_many_files(
        paths: List[str],
        include: Optional[List[str]] = None,
        exclude: Optional[List[str]] = None,
        use_default_excludes: Optional[bool] = True
) -> Dict[str, Any]:
    """
    Reads content from multiple files specified by paths or glob patterns within a configured target directory.
    For text files, it concatenates their content into a single string. It is primarily designed for text-based files.
    However, it can also process image (e.g., .png, .jpg) and PDF (.pdf) files if their file names or extensions are
    explicitly included in the 'paths' argument. For these explicitly requested non-text files, their data is read
    and included in a format suitable for model consumption (e.g., base64 encoded).

    This tool is useful when you need to understand or analyze a collection of files, such as:
    - Getting an overview of a codebase or parts of it (e.g., all TypeScript files in the 'src' directory).
    - Finding where specific functionality is implemented if the user asks broad questions about code.
    - Reviewing documentation files (e.g., all Markdown files in the 'docs' directory).
    - Gathering context from multiple configuration files.
    - When the user asks to "read all files in X directory" or "show me the content of all Y files".

    Use this tool when the user's query implies needing the content of several files simultaneously for context,
    analysis, or summarization. For text files, it uses default UTF-8 encoding and a '--- {filePath} ---' separator
    between file contents. The tool inserts a '--- End of content ---' after the last file. Ensure paths are
    relative to the target directory. Glob patterns like 'src/**/*.js' are supported. Avoid using for single files
    if a more specific single-file reading tool is available, unless the user specifically requests to process a
    list containing just one file via this tool. Other binary files (not explicitly requested as image/PDF) are
    generally skipped. Default excludes apply to common non-text files (except for explicitly requested images/PDFs)
    and large dependency directories unless 'useDefaultExcludes' is false.

    Args:
        paths (List[str]): Required. An array of glob patterns or paths relative to the tool's target directory.
                          Examples: ['src/**/*.ts'], ['README.md', 'docs/']
        include (List[str], optional): Optional. Additional glob patterns to include. These are merged with `paths`.
                                      Example: "*.test.ts" to specifically add test files if they were broadly excluded.
        exclude (List[str], optional): Optional. Glob patterns for files/directories to exclude. Added to default
                                      excludes if useDefaultExcludes is true. Example: "**/*.log", "temp/"
        use_default_excludes (bool, optional): Optional. Whether to apply a list of default exclusion patterns
                                              (e.g., node_modules, .git, binary files). Defaults to True.

    Returns:
        dict: A dictionary with status and execution results:
            - status: "success" or "failure"
            - data: Concatenated file contents with separators if successful
            - error_message: Error description if operation fails
            - output_truncated: Boolean indicating if output was truncated
            - processed_files: List of files that were successfully processed
            - skipped_files: List of files that were skipped and reasons
    """
    try:
        target_dir = get_dir_name()
        container_info = get_container_info()

        # Prepare exclusion patterns
        effective_excludes = []
        if use_default_excludes:
            effective_excludes.extend(get_default_excludes())
        if exclude:
            effective_excludes.extend(exclude)

        # Prepare search patterns
        search_patterns = paths + (include or [])

        # Find all matching files
        all_files = set()

        if container_info:
            # Docker execution - use find and glob commands
            from ..docker_container_manager import get_docker_manager
            docker_manager = get_docker_manager()

            def _wrap_in_shell(cmd: str) -> str:
                return f"/bin/sh -c \"{cmd}\""

            for pattern in search_patterns:
                # Convert glob pattern to find command
                if pattern.startswith("**/"):
                    # Recursive pattern like **/*.py
                    file_pattern = pattern[3:]  # Remove **/ prefix
                    find_command = f"find {target_dir} -type f -name '{file_pattern}' 2>/dev/null"
                elif "/" in pattern and "*" in pattern:
                    # Path with directory like src/*.py
                    find_command = f"find {target_dir} -path '{pattern}' -type f 2>/dev/null"
                elif "*" in pattern:
                    # Simple pattern like *.py
                    find_command = f"find {target_dir} -type f -name '{pattern}' 2>/dev/null"
                else:
                    # Specific file or directory
                    full_path = os.path.join(target_dir, pattern)
                    if os.path.exists(full_path):
                        if os.path.isfile(full_path):
                            all_files.add(full_path)
                        elif os.path.isdir(full_path):
                            find_command = f"find {full_path} -type f 2>/dev/null"
                        else:
                            # Try as glob pattern
                            find_command = f"find {target_dir} -path '{pattern}' -type f 2>/dev/null"
                    else:
                        # Try as glob pattern
                        find_command = f"find {target_dir} -path '{pattern}' -type f 2>/dev/null"

                # Execute find command if we have one
                if 'find_command' in locals():
                    result = docker_manager.execute_command(container_info, _wrap_in_shell(find_command))
                    if result["data"]:
                        stdout = result["data"].get("stdout", "")
                        file_matches = [line.strip() for line in stdout.split('\n') if line.strip()]
                        all_files.update(file_matches)
        else:
            # Local execution
            for pattern in search_patterns:
                # Handle absolute paths
                if os.path.isabs(pattern):
                    full_pattern = pattern
                else:
                    full_pattern = os.path.join(target_dir, pattern)

                # Execute glob search
                matches = glob_module.glob(full_pattern, recursive=True)

                # Filter out directories, keep only files
                file_matches = [match for match in matches if os.path.isfile(match)]
                all_files.update(file_matches)

        # Convert to list and filter
        file_list = list(all_files)

        # Apply ignore patterns
        if effective_excludes:
            file_list = filter_files_with_ignore_patterns(file_list, effective_excludes, target_dir)

        # Sort files for consistent output
        file_list.sort()

        # Process files
        processed_files = []
        skipped_files = []
        content_parts = []

        # Process each file
        for file_path in file_list:
            try:
                relative_path = os.path.relpath(file_path, target_dir)

                # Read file content using existing read_file tool
                file_result = read_file(file_path)

                if file_result["status"] == "success":
                    separator = f"--- {file_path} ---"
                    file_content = file_result["data"]

                    # Add warning if file was truncated
                    if file_result.get("output_truncated", False):
                        file_content = f"[WARNING: This file was truncated. To view the full content, use the 'read_file' tool on this specific file.]\n\n{file_content}"

                    content_parts.append(f"{separator}\n\n{file_content}\n\n")
                    processed_files.append(relative_path)
                else:
                    skipped_files.append({
                        "path": relative_path,
                        "reason": f"Read error: {file_result.get('error_message', 'Unknown error')}"
                    })
            except Exception as e:
                relative_path = os.path.relpath(file_path, target_dir)
                skipped_files.append({
                    "path": relative_path,
                    "reason": f"Unexpected error: {str(e)}"
                })

        # Prepare result
        display_message = f"### ReadManyFiles Result (Target Dir: `{target_dir}`)\n\n"

        if processed_files:
            display_message += f"Successfully read and concatenated content from **{len(processed_files)} file(s)**.\n"
            if len(processed_files) <= 10:
                display_message += "\n**Processed Files:**\n"
                for p in processed_files:
                    display_message += f"- `{p}`\n"
            else:
                display_message += f"\n**Processed Files (first 10 shown):**\n"
                for p in processed_files[:10]:
                    display_message += f"- `{p}`\n"
                display_message += f"- ...and {len(processed_files) - 10} more.\n"

        if skipped_files:
            if not processed_files:
                display_message += "No files were read and concatenated based on the criteria.\n"
            if len(skipped_files) <= 5:
                display_message += f"\n**Skipped {len(skipped_files)} item(s):**\n"
            else:
                display_message += f"\n**Skipped {len(skipped_files)} item(s) (first 5 shown):**\n"
            for f in skipped_files[:5]:
                display_message += f"- `{f['path']}` (Reason: {f['reason']})\n"
            if len(skipped_files) > 5:
                display_message += f"- ...and {len(skipped_files) - 5} more.\n"
        elif not processed_files and not skipped_files:
            display_message += "No files were read and concatenated based on the criteria.\n"

        # Add content terminator
        if content_parts:
            content_parts.append("--- End of content ---")
            result_content = "\n".join(content_parts)
        else:
            result_content = "No files matching the criteria were found or all were skipped."

        # Apply truncation like other tools
        result_content_truncated, _, was_truncated = truncate_output(result_content, "")

        return create_tool_response(
            success=True,
            data=result_content_truncated,
            output_truncated=was_truncated,
            processed_files=processed_files,
            skipped_files=skipped_files,
            display_message=display_message.strip()
        )

    except Exception as e:
        return create_tool_response(
            success=False,
            error_msg=f"Error in read_many_files: {str(e)}"
        )
