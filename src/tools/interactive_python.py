import re
from typing import Dict, Any, Optional

from langchain_core.tools import tool

from .common import (
    get_dir_name,
    get_container_info,
    truncate_output
)
from ..logging_manager import LoggerManager

logger = LoggerManager().logger


@tool("InteractivePython")
def interactive_python(
        code: str,
        description: Optional[str] = None,
        timeout: Optional[int] = 300000
) -> Dict[str, Any]:
    """
    Executes Python code in an interactive environment with optional timeout.

    IMPORTANT TOKEN AND OUTPUT LIMITS:
    - Output is automatically truncated at 5000 characters to prevent token exhaustion
    - Use specialized tools instead of basic commands to avoid hitting limits
    - For large operations, break them into smaller chunks

    Key usage notes:
    - The code argument is required and can contain newlines which will be properly handled
    - Optional timeout in milliseconds (up to 300000ms / 5 minutes, default: 300000ms)
    - Provide clear, concise description of what code does in 5-10 words

    Example usage for LLMs:
    - For help functions: {"code": "import tempfile
import os
help(tempfile.NamedTemporaryFile)", "description": "Getting help on NamedTemporaryFile"}
    - For simple expressions: {"code": "print(2+2)", "description": "Simple math calculation"}
    - For multi-line code:
      {
        "code": "x = 5
y = 10
print(f'The sum is {x+y}')",
        "description": "Multi-line variable assignment and printing"
      }

    Args:
        code (str): The Python code to execute (required). Can contain newlines which will be properly handled.
        description (str, optional): Clear, concise description of what this code does in 5-10 words.
        timeout (int, optional): Timeout in milliseconds (max 600000, default 120000)

    Returns:
        dict: A dictionary with status and execution results:
            - status: "success" or "failure"
            - data: Command output and metadata if successful, includes output_truncated boolean
            - error_message: Error description if execution failed
    """
    try:
        # Validate working directory
        if not get_dir_name():
            return {
                "status": "failure",
                "data": None,
                "error_message": "Working directory is not set"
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

        # Security: Avoid dangerous Python code patterns
        dangerous_patterns = [
            # System manipulation
            r'os\.system\s*\(',  # os.system calls
            r'subprocess\.',  # Subprocess operations
            # r'exec\(',  # Dynamic code execution
            # r'eval\(',  # Dynamic code evaluation
            # r'compile\(',  # Code compilation
            # r'__import__\(',  # Dynamic imports
            # r'importlib\.',  # Import manipulation

            # File system manipulation
            # r'shutil\.rmtree\s*\(',  # Recursive directory removal
            # r'os\.remove\s*\(',  # File removal
            # r'os\.unlink\s*\(',  # File removal
            # r'os\.rmdir\s*\(',  # Directory removal
            # r'os\.removedirs\s*\(',  # Directory removal
            # r'pathlib\.Path\.*\.unlink\(',  # Path removal

            # Network operations
            r'socket\.',  # Raw socket operations
            r'requests\.',  # HTTP requests
            r'urllib\.',  # URL operations
            r'http\.client\.',  # HTTP client

            # Process manipulation
            r'os\.kill\(',  # Process killing
            r'signal\.',  # Signal manipulation
            r'psutil\.',  # Process utilities

            # File operations with dangerous patterns
            # r'open\s*\(\s*.*\s*,\s*["\']w\+["\']\s*\)',  # Write/truncate mode
            # r'open\s*\(\s*.*\s*,\s*["\']a\+["\']\s*\)',  # Append mode with read

            # Dangerous built-ins
            r'delattr\(',  # Attribute deletion
            r'setattr\(',  # Attribute setting
            r'getattr\(',  # Attribute getting (when used with dangerous patterns)

            # Shell injection
            r'os\.popen\(',  # Shell command execution
            r'os\.spawn\w*\(',  # Process spawning
            r'os\.fork\(',  # Process forking
            r'os\.exec\w*\(',  # Process execution

            # Memory/file system abuse
            r'mmap\.',  # Memory mapping
            # r'tempfile\.',  # Temporary file manipulation

            # Import patterns that could be dangerous
            r'from\s+os\s+import\s+system',  # Importing system
            r'from\s+subprocess\s+import',  # Importing subprocess
        ]

        # Check for dangerous patterns
        for pattern in dangerous_patterns:
            if re.search(pattern, code):
                return {
                    "status": "failure",
                    "data": None,
                    "error_message": f"Code contains potentially dangerous pattern: {pattern}"
                }

        # Check for pytest/testing execution patterns
        test_patterns = [
            r'import\s+pytest',  # import pytest
            r'pytest\.main\(',  # pytest.main()
            r'subprocess\.run\(["\'].*pytest',  # subprocess.run(['pytest', ...])
            r'os\.system\(["\'].*pytest',  # os.system('pytest ...')
            r'exec\(.*pytest',  # exec(...pytest...)
            r'eval\(.*pytest',  # eval(...pytest...)
        ]

        test_warning_message = None
        for pattern in test_patterns:
            if re.search(pattern, code):
                test_warning_message = (
                    "WARNING: You are executing test code in the ANALYSIS environment. "
                    "This environment is DIFFERENT from the final test execution environment. "
                    "The final test will be executed in an ISOLATED, FRESH Docker container. "
                    "Results from this analysis environment may DIFFER significantly from the final execution results. "
                    "Do not rely on these results for final decision making about test success/failure."
                )
                break

        # Check if Docker container mode is enabled
        container_info = get_container_info()
        if container_info:
            # Use Python executable path from container info
            python_executable = container_info.python_executable

            # Execute Python code in container
            from ..docker_container_manager import get_docker_manager
            docker_manager = get_docker_manager()
            # Use shlex.quote to properly escape the code for shell execution
            import shlex
            command = f"timeout {timeout_seconds} {python_executable} -c {shlex.quote(code)}"
            result = docker_manager.execute_command(container_info, command)

            if result["data"] is None:
                return {"stdout": "", "stderr": result["error_message"], "return_code": -1}

            test_output = result["data"]["stdout"]
            test_error = result["data"].get("stderr", "")

            # 检查是否是超时情况
            if "timed out" in test_output or "timed out" in test_error:
                timeout_msg = f"Time out: The process exceeded the {timeout_seconds}-second limit in Docker container. Command: {command}"
                logger.error(f"Test execution timed out in container: {timeout_msg}")
                timeout_output = {
                    "stdout": None,
                    "stderr": timeout_msg,
                    "return_code": -1
                }
                return timeout_output

            # Apply character truncation limit to Docker results too
            if result["data"]:
                exit_code = result["data"]["return_code"]
                stdout = result["data"].get("stdout", "")
                stderr = result["data"].get("stderr", "")

                # Add pytest warning to output if detected
                if test_warning_message:
                    stderr = f"{test_warning_message}\n\n{stderr}"

                stdout, stderr, truncated = truncate_output(stdout, stderr, 5000)

                result["data"]["exit_code"] = exit_code
                result["data"]["stdout"] = stdout
                result["data"]["stderr"] = stderr
                result["data"]["output_truncated"] = truncated

            return result

        # Execute code locally with timeout
        import subprocess
        import sys

        # Properly escape the code for command line execution
        import shlex
        process = subprocess.Popen(
            [sys.executable, "-c", shlex.quote(code)],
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

            # Apply character truncation limit
            stdout, stderr, truncated = truncate_output(stdout, stderr, 5000)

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
                    "error_message": f"Code execution failed with return code {return_code}"
                }

        except subprocess.TimeoutExpired:
            process.kill()
            stdout, stderr = process.communicate()

            # Add pytest warning to output if detected
            if test_warning_message:
                stderr = f"{test_warning_message}\n\n{stderr}"

            # Apply character truncation limit even for timeout cases
            stdout, stderr, truncated = truncate_output(stdout, stderr, 5000)

            return {
                "status": "failure",
                "data": {
                    "stdout": stdout,
                    "stderr": stderr,
                    "return_code": process.returncode,
                    "output_truncated": truncated
                },
                "error_message": f"Code execution timed out after {timeout}ms"
            }

    except Exception as e:
        return {
            "status": "failure",
            "data": None,
            "error_message": f"Error executing code: {str(e)}"
        }
