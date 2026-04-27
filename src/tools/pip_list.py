import subprocess
from typing import Dict, Any

from langchain_core.tools import tool

from .common import (
    get_dir_name,
    get_container_info,
    truncate_output
)


@tool("PipList")
def pip_list(
        outdated: bool = False,
        output_format: str = None
) -> Dict[str, Any]:
    """
    Lists installed Python packages using pip list command.

    This tool displays currently installed Python packages and their versions.
    It works in both Docker containers and local environments, automatically
    detecting the appropriate execution mode.

    Args:
        outdated (bool): Show only packages with newer versions available. Default: False
        output_format (str): Output format. Options: 'json', 'columns', 'freeze', 'list'. Default: None (standard list)

    Returns:
        dict: A dictionary with execution status and raw output:
            - status: "success" or "failure"
            - data: Contains stdout, stderr, return_code, and environment info
            - error_message: Error description if failed

    Examples:
        pip_list()                    # Show all packages
        pip_list(outdated=True)       # Show outdated packages only
        pip_list(format="json")       # JSON format output
        pip_list(outdated=True, format="json")  # Outdated packages in JSON
    """
    try:
        container_info = get_container_info()
        if container_info:
            # Docker mode
            from ..docker_container_manager import get_docker_manager
            command = f"{container_info.python_executable} -m pip list" if container_info.python_executable else "python -m pip list"
            if outdated:
                command += " --outdated"
            if output_format and output_format != "list":
                command += f" --format {output_format}"
            docker_manager = get_docker_manager()

            result = docker_manager.execute_command(container_info, command)

            if result["status"] == "success":
                stdout = result["data"]["stdout"]
                stderr = ""
                stdout, stderr, truncated = truncate_output(stdout, stderr, 5000)
                return {
                    "status": "success",
                    "data": {
                        "stdout": stdout,
                        "stderr": stderr,
                        "output_truncated": truncated,
                    },
                    "error_message": None
                }
            else:
                return {
                    "status": "failure",
                    "data": None,
                    "error_message": result.get("error_message", "Execution failed")
                }

        command = "python -m pip list"
        if outdated:
            command += " --outdated"
        if output_format and output_format != "list":
            command += f" --format {output_format}"

        # Local mode
        # Execute command using subprocess like bash tool
        process = subprocess.Popen(
            command,
            shell=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            cwd=get_dir_name()
        )

        stdout, stderr = process.communicate()
        return_code = process.returncode

        stdout, stderr, truncated = truncate_output(stdout, stderr, 5000)

        return {
            "status": "success" if return_code == 0 else "failure",
            "data": {
                "stdout": stdout,
                "stderr": stderr,
                "output_truncated": truncated,
            },
            "error_message": None if return_code == 0 else f"pip list failed with return code {return_code}"
        }

    except Exception as e:
        return {
            "status": "failure",
            "data": None,
            "error_message": f"Error executing pip list: {str(e)}"
        }
