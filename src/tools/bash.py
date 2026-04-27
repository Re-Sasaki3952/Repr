import os
import re
import shlex
import subprocess
from typing import Dict, Any, Optional

from langchain_core.tools import tool

from .common import (
    get_dir_name,
    get_container_info,
    truncate_output,
)
from ..logging_manager import LoggerManager

logger = LoggerManager().logger


@tool("Bash")
def bash(
        command: str,
        description: Optional[str] = None,
        timeout: Optional[int] = 300000
) -> Dict[str, Any]:
    """
    Executes a given bash command in a persistent shell session with optional timeout, ensuring proper handling and security measures.

    IMPORTANT TOKEN AND OUTPUT LIMITS:
    - Output is automatically truncated at 5000 characters to prevent token exhaustion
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
    - Output automatically truncated at 5000 characters with truncation indicator
    - CRITICAL: Use dedicated tools (Grep, Glob, Read) instead of basic commands
    - When chaining commands, use ';' or '&&' operators, not newlines
    - Maintain working directory using absolute paths, avoid 'cd' commands

    For specialized operations:
    - File search: Use 'Glob' tool instead of 'find' command.
    - Content search: Use 'Grep' tool instead of 'grep' command.
    - File reading: Use 'Read' tool instead of 'cat/head/tail' command.
    - Python execute: Use 'InteractivePython' tool instead of 'python' command.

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

        # Check for pytest/testing commands and add warning
        pytest_patterns = [
            r'pytest\s+',  # pytest test_file.py
            r'python\s+-m\s+pytest',  # python -m pytest test_file.py
            r'py\.test\s+',  # py.test test_file.py
            r'python\s+-c\s+["\'].*pytest',  # python -c "import pytest; ..."
            r'python\s+-c\s+["\'].*\.main\(',  # python -c "pytest.main(...)"
            r'python\s+.*test.*\.py',  # python test_something.py
            r'python\s+-c\s+["\'].*exec\(',  # python -c "exec(open('test.py').read())"
        ]

        test_warning_message = None
        for pattern in pytest_patterns:
            if re.search(pattern, command):
                test_warning_message = (
                    "WARNING: You are executing a test command in the ANALYSIS environment. "
                    "This environment is DIFFERENT from the final test execution environment. "
                    "The final test will be executed in an ISOLATED, FRESH Docker container. "
                    "Results from this analysis environment may DIFFER significantly from the final execution results. "
                    "Do not rely on these results for final decision making about test success/failure."
                )
                break

        # Security: Avoid dangerous commands
        dangerous_patterns = [
            # Destructive file operations
            r'rm\s+-rf\s+/',  # rm -rf on root
            r'rm\s+-rf\s+\*',  # rm -rf with wildcards
            r'rm\s+-rf\s+~',  # rm -rf home directory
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
                exit_code = result["data"]["return_code"]
                stdout = result["data"].get("stdout", "")
                stderr = result["data"].get("stderr", "")

                # Add pytest warning to output if detected
                if test_warning_message:
                    stderr = f"{test_warning_message}\n\n{stderr}"

                stdout, stderr, truncated = truncate_output(stdout, stderr)

                result["data"]["exit_code"] = exit_code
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

            # Add pytest warning to output if detected
            if test_warning_message:
                stderr = f"{test_warning_message}\n\n{stderr}"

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

            # Add pytest warning to output if detected
            if test_warning_message:
                stderr = f"{test_warning_message}\n\n{stderr}"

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
