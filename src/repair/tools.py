import logging
import os
import re
import shlex
import subprocess
from typing import Dict, Any, Optional, List

from langchain_core.tools import tool

from ..tools.common import (
    get_dir_name,
    get_container_info,
    truncate_output
)

logger = logging.getLogger(__name__)


@tool("TextEditor")
def text_editor(
        command: str,
        path: str,
        view_range: Optional[List[int]] = None,
        max_depth: Optional[int] = None,
        old_str: Optional[str] = None,
        new_str: Optional[str] = None,
        allow_multi: Optional[bool] = None,
        delete_range: Optional[List[int]] = None,
        insert_line: Optional[int] = None,
        file_text: Optional[str] = None
) -> Dict[str, Any]:
    """
    A powerful tool for viewing, creating, and editing files directly within the project's environment.

    This tool has several commands, each with its own set of parameters:
    - `view`: Display file or directory contents.
      - `path`: The absolute path to the file or directory.
      - `view_range` (optional): For files, a list `[start, end]` to show a specific line range (1-indexed).
      - `max_depth` (optional): For directories, the max depth to list contents (default: 2).
    - `create`: Create a new file.
      - `path`: The absolute path of the file to create.
      - `file_text`: The initial content for the new file.
    - `str_replace`: Find and replace a string in a file.
      - `path`: The absolute path to the file.
      - `old_str`: The exact string to be replaced.
      - `new_str`: The string to replace `old_str` with.
      - `allow_multi` (optional): Set to `True` to replace all occurrences. If `False` (default), it will error if more than one occurrence is found.
    - `insert`: Insert text into a file.
      - `path`: The absolute path to the file.
      - `insert_line`: The line number *before* which the text will be inserted. Use 0 to insert at the beginning.
      - `new_str`: The text to insert.
    - `delete`: Delete lines from a file.
      - `path`: The absolute path to the file.
      - `delete_range`: A list `[start, end]` specifying the inclusive range of lines to delete (1-indexed).
    """
    container_info = get_container_info()
    if not container_info:
        return {"status": "failure", "message": "This tool can only be used within a Docker container environment."}

    from ..docker_container_manager import get_docker_manager
    docker_manager = get_docker_manager()

    def _format_output(content: str, descriptor: str, start_line: int = 1):
        """Formats content with line numbers, like `cat -n`."""
        lines = content.splitlines()
        numbered_lines = [f"{i + start_line:6}\t{line}" for i, line in enumerate(lines)]
        output = "\n".join(numbered_lines)
        truncated_output, _, _ = truncate_output(output, "")
        return f"Here's the content from {descriptor}:\n{truncated_output}"

    def _read_file(file_path: str) -> Optional[str]:
        """Reads a file from the container."""
        res = docker_manager.execute_command(container_info, f"cat {file_path}")
        if res["status"] == "success":
            return res["data"]["stdout"]
        return None

    def _write_file(file_path: str, content: str) -> bool:
        """Writes content to a file in the container."""
        # Using heredoc for safety
        write_cmd = f"cat <<'EOF' > {file_path}\n{content}\nEOF"
        res = docker_manager.execute_command(container_info, write_cmd)
        return res["status"] == "success"

    # --- Command Dispatch ---
    try:
        # Validate path for all commands except 'create'
        if command != "create":
            path_exists_res = docker_manager.execute_command(container_info, f"test -e {path}")
            if path_exists_res["data"]["return_code"] != 0:
                return {"status": "failure", "message": f"Path does not exist: {path}"}

        if command == "view":
            is_dir_res = docker_manager.execute_command(container_info, f"test -d {path}")
            if is_dir_res["data"]["return_code"] == 0:  # It's a directory
                depth = max_depth if max_depth is not None else 2
                view_cmd = f"find {path} -maxdepth {depth} -not -path '*/\\.*'"
                result = docker_manager.execute_command(container_info, view_cmd)
                return {"status": "success", "content": f"Directory listing for {path}:\n{result['data']['stdout']}"}
            else:  # It's a file
                content = _read_file(path)
                if content is None:
                    return {"status": "failure", "message": f"Could not read file: {path}"}

                lines = content.splitlines()
                start, end = 1, len(lines)

                if view_range:
                    if len(view_range) == 2 and view_range[0] > 0 and view_range[1] >= view_range[0]:
                        start = view_range[0]
                        end = min(view_range[1], len(lines))
                    else:
                        return {"status": "failure", "message": "Invalid view_range provided."}

                content_slice = "\n".join(lines[start - 1:end])
                return {"status": "success", "content": _format_output(content_slice, f"file {path}", start)}

        elif command == "create":
            path_exists_res = docker_manager.execute_command(container_info, f"test -e {path}")
            if path_exists_res["data"]["return_code"] == 0:
                return {"status": "failure", "message": f"File already exists, cannot create: {path}"}
            if file_text is None:
                return {"status": "failure", "message": "file_text is required for create command."}
            if _write_file(path, file_text):
                return {"status": "success", "content": f"File {path} created successfully."}
            else:
                return {"status": "failure", "message": f"Failed to create file: {path}"}

        elif command == "str_replace":
            if old_str is None or new_str is None:
                return {"status": "failure", "message": "old_str and new_str are required for str_replace."}

            content = _read_file(path)
            if content is None:
                return {"status": "failure", "message": f"Could not read file: {path}"}

            occurrences = content.count(old_str)
            if not allow_multi and occurrences > 1:
                return {"status": "failure",
                        "message": f"Found {occurrences} occurrences of '{old_str}'. Aborting as 'allow_multi' is not set."}
            if occurrences == 0:
                return {"status": "failure", "message": f"String '{old_str}' not found in file."}

            new_content = content.replace(old_str, new_str)
            if _write_file(path, new_content):
                return {"status": "success",
                        "content": f"Replaced {occurrences} occurrence(s) of '{old_str}' in {path}."}
            else:
                return {"status": "failure", "message": f"Failed to write changes to file: {path}"}

        elif command == "insert":
            if insert_line is None or new_str is None:
                return {"status": "failure", "message": "insert_line and new_str are required for insert."}

            content = _read_file(path)
            if content is None:
                return {"status": "failure", "message": f"Could not read file: {path}"}

            lines = content.splitlines()
            if not (0 <= insert_line <= len(lines)):
                return {"status": "failure",
                        "message": f"insert_line {insert_line} is out of bounds. File has {len(lines)} lines."}

            new_lines = new_str.splitlines()
            lines[insert_line:insert_line] = new_lines
            new_content = "\n".join(lines)

            if _write_file(path, new_content):
                return {"status": "success", "content": f"Inserted text at line {insert_line} in {path}."}
            else:
                return {"status": "failure", "message": f"Failed to write changes to file: {path}"}

        elif command == "delete":
            if delete_range is None or len(delete_range) != 2:
                return {"status": "failure", "message": "delete_range must be a list of two integers [start, end]."}

            content = _read_file(path)
            if content is None:
                return {"status": "failure", "message": f"Could not read file: {path}"}

            lines = content.splitlines()
            start, end = delete_range[0], delete_range[1]

            if not (1 <= start <= end <= len(lines)):
                return {"status": "failure",
                        "message": f"delete_range {delete_range} is out of bounds. File has {len(lines)} lines."}

            del lines[start - 1:end]
            new_content = "\n".join(lines)

            if _write_file(path, new_content):
                return {"status": "success", "content": f"Deleted lines {start} to {end} from {path}."}
            else:
                return {"status": "failure", "message": f"Failed to write changes to file: {path}"}

        else:
            return {"status": "failure", "message": f"Unknown command '{command}' for TextEditor tool."}

    except Exception as e:
        logger.error(f"Error during text_editor execution: {e}")
        return {"status": "failure", "message": f"An unexpected error occurred: {str(e)}"}


@tool("Submit")
def submit() -> Dict[str, Any]:
    """
    Finalizes the task and generates the patch file with all the code changes.

    Call this tool ONLY when you have completed all necessary code modifications and are ready to submit your final solution.

    This tool will:
    1. Check if any test files were modified. If so, it will fail.
    2. Generate a patch of all your changes.
    3. Signal that the task is complete.
    """
    try:
        container_info = get_container_info()
        if not container_info:
            return {
                "status": "failure",
                "message": "This tool can only be used within a Docker container environment."
            }

        from ..docker_container_manager import get_docker_manager
        docker_manager = get_docker_manager()

        # 1. Check for modified test files
        check_changes_cmd = "git status --porcelain"
        result = docker_manager.execute_command(container_info, check_changes_cmd)

        if result["status"] != "success":
            error_details = result.get('error_message') or result.get('data', {}).get('stderr')
            return {
                "status": "failure",
                "message": f"Failed to check git status: {error_details}"
            }

        changed_files_output = result["data"].get("stdout", "").strip()
        if not changed_files_output:
            return {
                "status": "success",
                "message": "No changes detected. Nothing to submit."
            }

        changed_files = changed_files_output.split("\n")
        for line in changed_files:
            parts = line.strip().split()
            if len(parts) > 1:
                file_path = parts[-1]
                file_path_lower = file_path.lower()
                path_parts = file_path_lower.split('/')
                filename = path_parts[-1]

                is_test_file = False
                # Check if any directory component is 'test' or 'tests'.
                if any(part in ('test', 'tests') for part in path_parts[:-1]):
                    is_test_file = True

                # Check filename conventions
                if not is_test_file and (filename.startswith('test_') or filename.endswith('_test.py')):
                    is_test_file = True

                if is_test_file:
                    # Exclude pytest's internal source code from being flagged as a test file.
                    if '_pytest' in path_parts:
                        continue

                    return {
                        "status": "failure",
                        "message": f"Modification of test files is not allowed. Found modified test file: '{file_path}'. Please revert the changes to this file before submitting. You can do this with `git checkout -- /path/to/test/file.py`"
                    }

        # 2. Stage changes and create patch
        submit_cmd = "git add -A && git diff --cached > /root/model.patch"
        result = docker_manager.execute_command(container_info, submit_cmd)

        if result["status"] != "success" or result["data"].get("return_code") != 0:
            error_details = result.get('error_message') or result['data'].get('stderr')
            return {
                "status": "failure",
                "message": f"Failed to create patch: {error_details}"
            }

        # Read the patch content to return it
        read_patch_cmd = "cat /root/model.patch"
        patch_content_result = docker_manager.execute_command(container_info, read_patch_cmd)
        if patch_content_result["status"] != "success" or not patch_content_result["data"].get("stdout"):
            return {
                "status": "failure",
                "message": f"Patch created successfully, but failed to read its content: {patch_content_result.get('error_message') or patch_content_result.get('data', {}).get('stderr')}"
            }

        patch_content = patch_content_result["data"]["stdout"]
        if not patch_content.strip():
            return {
                "status": "success",
                "message": "No changes detected. The generated patch is empty.",
                "patch": ""
            }

        return {
            "status": "success",
            "message": "Patch created successfully.",
            "patch": patch_content
        }

    except Exception as e:
        logger.error(f"Error during submit: {e}")
        return {
            "status": "failure",
            "message": f"An unexpected error occurred: {str(e)}"
        }


@tool("Bash")
def bash(
        command: str,
        description: Optional[str] = None,
        timeout: Optional[int] = 300000
) -> Dict[str, Any]:
    """
    Executes a given bash command in a persistent shell session with optional timeout, ensuring proper handling and security measures.

    IMPORTANT TOKEN AND OUTPUT LIMITS:
    - Output is automatically truncated at 30,000 characters to prevent token exhaustion
    - Use specialized tools instead of basic commands to avoid hitting limits
    - For large operations, break them into smaller chunks

    Before executing the command, follow these steps:

    1. Directory Verification:
       - If creating files/directories, verify parent directory exists
       - Example: before 'mkdir foo/bar', check that 'foo' exists

    2. Command Execution:
       - Always quote file paths containing spaces: cd "/path with spaces/file.txt"
       - Examples of proper quoting:
         • cd "/Users/name/My Documents" (correct)
         • cd /Users/name/My Documents (incorrect - will fail)
         • python "/path/with spaces/script.py" (correct)
         • python /path/with spaces/script.py (incorrect - will fail)

    Usage notes:
    - The command argument is required
    - Optional timeout in milliseconds (up to 300000ms / 5 minutes, default: 300000ms)
    - Provide clear, concise description of what command does in 5-10 words
    - Output automatically truncated at 30,000 characters with truncation indicator
    - When chaining commands, use ';' or '&&' operators, not newlines
    - Maintain working directory using absolute paths, avoid 'cd' commands

    Args:
        command (str): The command to execute (required)
        description (str, optional): Clear, concise description of what this command does in 5-10 words.
            Examples:
            - Input: ls → Output: Lists files in current directory
        timeout (int, optional): Timeout in milliseconds (max 300000, default 300000)

    Returns:
        dict: A dictionary with status and execution results:
            - status: "success" or "failure"
            - data: Command output and metadata if successful, includes output_truncated boolean
            - error_message: Error description if execution failed
    """
    try:
        # Validate working directory
        # Check if we're in a Docker container environment
        container_info = get_container_info()
        if container_info:
            # For Docker environment, we need to check path existence within the container
            from ..docker_container_manager import get_docker_manager
            docker_manager = get_docker_manager()

            # Check if working directory exists in container
            check_path_cmd = f"if [ -e '{get_dir_name()}' ]; then echo 'exists'; else echo 'not_exists'; fi"
            path_result = docker_manager.execute_command(container_info, check_path_cmd)

            if path_result["status"] != "success" or path_result["data"].get("stdout", "").strip() != "exists":
                return {
                    "status": "failure",
                    "data": None,
                    "error_message": f"Working directory does not exist in container: {get_dir_name()}"
                }

            # Check if path is a directory in container
            check_type_cmd = f"if [ -d '{get_dir_name()}' ]; then echo 'valid'; else echo 'invalid'; fi"
            type_result = docker_manager.execute_command(container_info, check_type_cmd)

            if type_result["status"] != "success" or type_result["data"].get("stdout", "").strip() != "valid":
                return {
                    "status": "failure",
                    "data": None,
                    "error_message": f"Working directory path is not a directory in container: {get_dir_name()}"
                }
        else:
            # For local environment
            if not os.path.exists(get_dir_name()):
                return {
                    "status": "failure",
                    "data": None,
                    "error_message": f"Working directory does not exist: {get_dir_name()}"
                }

            if not os.path.isdir(get_dir_name()):
                return {
                    "status": "failure",
                    "data": None,
                    "error_message": f"Working directory path is not a directory: {get_dir_name()}"
                }

        # Set default timeout (2 minutes)
        if timeout is None:
            timeout = 120000  # 2 minutes in milliseconds
        timeout_seconds = timeout / 1000  # Convert to seconds

        # Validate timeout
        if timeout > 300000:
            return {
                "status": "failure",
                "data": None,
                "error_message": "Timeout cannot exceed 300000ms (5 minutes)"
            }

        # Security: Avoid dangerous commands
        dangerous_patterns = [
            # Destructive file operations
            r'>\s*/dev/sd[a-z]',  # Direct disk writes
            r'dd\s+.*of=/dev/',  # DD operations to devices

            # System manipulation
            r'mkfs\s+',  # Format filesystem
            r'fdisk\s+',  # Disk partitioning
            r'parted\s+',  # Partition manipulation
            r'mount\s+.*--bind\s+/',  # Dangerous bind mounts
            r'umount\s+/',  # Unmounting root

            # Permission abuse
            r'chmod\s+[0-7]{3,4}\s+/',  # Dangerous chmod on root
            r'chown\s+.*:\s*/',  # Dangerous chown on root
            r'sudo\s+chmod\s+777\s+/',  # Overly permissive permissions

            # Process/system bombs
            r':\s*{\s*:\s*|\|\s*\|\s*}\s*',  # Fork bombs
            r'while\s+true.*do.*done',  # Infinite loops
            r'yes\s*\|',  # Yes pipe bombs
            r'cat\s+/dev/urandom',  # Random data floods

            # Network security
            r'nc\s+.*-l.*-e',  # Netcat reverse shells
            r'bash\s+-i\s+>&\s+/dev/tcp/',  # Bash reverse shells
            r'curl\s+.*\|\s*bash',  # Curl pipe to bash
            r'wget\s+.*-O-\s*\|\s*bash',  # Wget pipe to bash

            # System information leakage
            r'cat\s+/etc/shadow',  # Password hashes
            r'cat\s+/etc/passwd.*root',  # Root user info
            r'find\s+.*-name\s+.*\*key\*',  # SSH key searches
            r'grep\s+-r\s+.*password',  # Password searches

            # Service manipulation
            r'systemctl\s+stop\s+ssh',  # Disable SSH
            r'service\s+.*stop',  # Stop critical services
            r'killall\s+-9',  # Force kill all processes
            r'pkill\s+-f\s+.*',  # Kill processes by pattern

            # File system abuse
            r'/dev/null.*>\s*/etc/',  # Null out config files
            r'>\s*/etc/passwd',  # Overwrite passwd
            r'>\s*/etc/shadow',  # Overwrite shadow
            r'truncate\s+-s\s+0',  # Truncate files to zero

            # Crypto mining / resource abuse
            r'bitcoin|monero|mining',  # Crypto mining
            r'stress\s+--cpu',  # CPU stress testing
            r':(){ :|: & };:',  # Classic fork bomb
        ]

        for pattern in dangerous_patterns:
            if re.search(pattern, command):
                return {
                    "status": "failure",
                    "data": None,
                    "error_message": "Command contains potentially dangerous patterns"
                }

        # Add timeout
        command_with_timeout = f"timeout {timeout_seconds} bash -c {shlex.quote(command)}"
        # Check if Docker container mode is enabled
        container_info = get_container_info()
        if container_info:
            from ..docker_container_manager import get_docker_manager
            docker_manager = get_docker_manager()

            result = docker_manager.execute_command(container_info, command_with_timeout)

            # Apply 30k character truncation limit to Docker results too
            if result["data"]:
                stdout = result["data"].get("stdout", "")
                stderr = result["data"].get("stderr", "")

                stdout, stderr, truncated = truncate_output(stdout, stderr)

                result["data"]["stdout"] = stdout
                result["data"]["stderr"] = stderr
                result["data"]["output_truncated"] = truncated

            return result

        # Execute command locally with timeout
        process = subprocess.Popen(
            command,
            shell=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            cwd=get_dir_name()
        )

        try:
            stdout, stderr = process.communicate(timeout=timeout_seconds)
            return_code = process.returncode

            # Apply 30k character truncation limit
            stdout, stderr, truncated = truncate_output(stdout, stderr)

            if return_code == 0:
                return {
                    "status": "success",
                    "data": {
                        "stdout": stdout,
                        "stderr": stderr,
                        "return_code": return_code,
                        "description": description,
                        "output_truncated": truncated
                    },
                    "error_message": None
                }
            else:
                return {
                    "status": "failure",
                    "data": {
                        "stdout": stdout,
                        "stderr": stderr,
                        "return_code": return_code,
                        "output_truncated": truncated
                    },
                    "error_message": f"Command failed with return code {return_code}"
                }

        except subprocess.TimeoutExpired:
            process.kill()
            stdout, stderr = process.communicate()

            # Apply 30k character truncation limit even for timeout cases
            stdout, stderr, truncated = truncate_output(stdout, stderr)

            return {
                "status": "failure",
                "data": {
                    "stdout": stdout,
                    "stderr": stderr,
                    "return_code": process.returncode,
                    "output_truncated": truncated
                },
                "error_message": f"Command timed out after {timeout}ms"
            }

    except Exception as e:
        return {
            "status": "failure",
            "data": None,
            "error_message": f"Error executing command: {str(e)}"
        }
