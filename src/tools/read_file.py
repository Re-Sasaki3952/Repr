import os
from typing import Dict, Any, Optional

from langchain_core.tools import tool

from .common import (
    get_dir_name,
    get_container_info,
    truncate_output,
    create_tool_response
)


@tool("ReadFile")
def read_file(file_path: str,
              offset: Optional[int] = None,
              limit: Optional[int] = None) -> Dict[str, Any]:
    """
    Reads a file from the local filesystem. You can access any file directly by using this tool.
    Assume this tool is able to read all files on the machine. If the User provides a path to a file assume that path is valid. It is okay to read a file that does not exist; an error will be returned.

    Usage:
    - The file_path parameter must be an absolute path, not a relative path
    - By default, it reads up to 10000 characters starting from the beginning of the file
    - You can optionally specify a line offset and limit (especially handy for long files), but it's recommended to read the whole file by not providing these parameters
    - If you read a file that exists but has empty contents you will receive a system reminder warning in place of file contents.

    Args:
        file_path (str): The absolute path to the file to read (required)
        offset (int, optional): The line number to start reading from
        limit (int, optional): The number of lines to read

    Returns:
        dict: A dictionary with status and execution results:
            - status: "success" or "failure"
            - data: File contents with line numbers if successful
            - error_message: Error description if read fails
            - output_truncated: Boolean indicating if output was truncated
    """
    try:
        # Validate file path
        if not file_path:
            return create_tool_response(
                success=False,
                error_msg="File path cannot be empty"
            )

        # Convert relative path to absolute if needed
        if not os.path.isabs(file_path):
            file_path = os.path.abspath(os.path.join(get_dir_name(), file_path))

        # Check if Docker container mode is enabled
        container_info = get_container_info()
        if container_info:
            # Docker execution - use cat with line numbers like other tools
            from ..docker_container_manager import get_docker_manager
            docker_manager = get_docker_manager()

            def _wrap_in_shell(cmd: str) -> str:
                # 把命令包裹进 /bin/sh -c
                return f"/bin/sh -c \"{cmd}\""

            # Check if path is a directory in Docker
            dir_check_cmd = _wrap_in_shell(f"test -d '{file_path}' && echo 'IS_DIR' || echo 'NOT_DIR'")
            dir_result = docker_manager.execute_command(container_info, dir_check_cmd)
            if dir_result.get("data", {}).get("stdout", "").strip() == "IS_DIR":
                return create_tool_response(
                    success=False,
                    error_msg=f"Path is a directory, not a file: {file_path}"
                )

            if offset is not None and limit is not None:
                end_line = offset + limit - 1
                raw_cmd = f"sed -n '{offset},{end_line}p' '{file_path}' | nl -ba"
                command = _wrap_in_shell(raw_cmd)
            elif offset is not None:
                end_line = offset + 1999
                raw_cmd = f"sed -n '{offset},{end_line}p' '{file_path}' | nl -ba"
                command = _wrap_in_shell(raw_cmd)
            elif limit is not None:
                raw_cmd = f"head -n {limit} '{file_path}' | nl -ba"
                command = _wrap_in_shell(raw_cmd)
            else:
                raw_cmd = f"head -n 2000 '{file_path}' | nl -ba"
                command = _wrap_in_shell(raw_cmd)

            result = docker_manager.execute_command(container_info, command)

            if result["data"]:
                stdout = result["data"].get("stdout", "")
                stderr = result["data"].get("stderr", "")

                # Check for file not found
                if "No such file or directory" in stdout or "No such file or directory" in stderr:
                    return create_tool_response(
                        success=False,
                        error_msg=f"File not found: {file_path}"
                    )

                # Apply truncation like other tools
                stdout_truncated, _, was_truncated = truncate_output(stdout, stderr, 10000)

                # Check if file is empty and provide hint
                if not stdout_truncated.strip():
                    return create_tool_response(
                        success=True,
                        data="Warning: The file exists but has empty contents. This might indicate:\n- A new/template file that hasn't been implemented yet\n- A file that was accidentally cleared\n- A log file that hasn't been written to\n- Consider checking if this is the intended file or if content should be added",
                        output_truncated=was_truncated
                    )

                return create_tool_response(
                    success=True,
                    data=stdout_truncated,
                    output_truncated=was_truncated
                )
            else:
                return create_tool_response(
                    success=False,
                    error_msg=f"Execution failed: {result.get('error_message', 'Unknown error')}"
                )

        # Local execution
        if not os.path.exists(file_path):
            return create_tool_response(
                success=False,
                error_msg=f"File not found: {file_path}"
            )

        if os.path.isdir(file_path):
            return create_tool_response(
                success=False,
                error_msg=f"Path is a directory, not a file: {file_path}"
            )

        # Read file locally
        try:
            with open(file_path, 'r', encoding='utf-8') as f:
                lines = f.readlines()

                # Apply offset and limit
                if offset is not None:
                    start_idx = max(0, offset - 1)  # Convert to 0-based index
                    if limit is not None:
                        lines = lines[start_idx:start_idx + limit]
                    else:
                        lines = lines[start_idx:start_idx + 2000]  # Default limit
                elif limit is not None:
                    lines = lines[:limit]
                else:
                    lines = lines[:2000]  # Default limit of 2000 lines

        except UnicodeDecodeError:
            # Try with latin-1 encoding
            try:
                with open(file_path, 'r', encoding='latin-1') as f:
                    lines = f.readlines()
                    if offset is not None:
                        start_idx = max(0, offset - 1)
                        if limit is not None:
                            lines = lines[start_idx:start_idx + limit]
                        else:
                            lines = lines[start_idx:start_idx + 2000]
                    elif limit is not None:
                        lines = lines[:limit]
                    else:
                        lines = lines[:2000]
            except Exception:
                return create_tool_response(
                    success=False,
                    error_msg=f"Unable to decode file: {file_path}"
                )

        # Format with line numbers
        formatted_lines = []
        start_line = offset if offset is not None else 1

        for i, line in enumerate(lines):
            line_num = start_line + i
            # Truncate very long lines
            if len(line) > 2000:
                line = line[:2000] + "... [LINE TRUNCATED]"
            formatted_lines.append(f"{line_num:6d}\t{line.rstrip()}")

        content = "\n".join(formatted_lines)

        # Apply truncation like other tools
        content_truncated, _, was_truncated = truncate_output(content, "")

        # Check if file is empty and provide hint
        if not content_truncated.strip():
            return create_tool_response(
                success=True,
                data="Warning: The file exists but has empty contents. This might indicate:\n- A new/template file that hasn't been implemented yet\n- A file that was accidentally cleared\n- A log file that hasn't been written to\n- Consider checking if this is the intended file or if content should be added",
                output_truncated=was_truncated
            )

        return create_tool_response(
            success=True,
            data=content_truncated,
            output_truncated=was_truncated
        )

    except PermissionError:
        return create_tool_response(
            success=False,
            error_msg=f"Permission denied: {file_path}"
        )
    except Exception as e:
        return create_tool_response(
            success=False,
            error_msg=f"Error reading file: {str(e)}"
        )
