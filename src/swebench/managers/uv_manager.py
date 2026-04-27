"""
UV dependency manager implementation.

This module implements the uv package manager interface.
"""

from ..config import InstallConfig
from ..dependency_manager import DependencyManager
from ..security_utils import SecurityUtils


class UvManager(DependencyManager):
    """UV dependency manager"""

    def install(self, config: InstallConfig) -> bool:
        """
        Install dependencies using uv.
        
        Args:
            config: Installation configuration
            
        Returns:
            True if installation successful, False otherwise
        """
        commands = []
        python_exe = str(self.python_path)

        if config.sync:
            commands.append(["uv", "sync", "--python", python_exe])
        elif config.requirements_files:
            for req_file in config.requirements_files:
                req_path = SecurityUtils.escape_command_arg(req_file)
                commands.append(["uv", "pip", "install", "--python", python_exe, "-r", req_path])
        elif config.packages:
            for pkg in config.packages:
                escaped_pkg = SecurityUtils.escape_command_arg(pkg)
                commands.append(["uv", "pip", "install", "--python", python_exe, escaped_pkg])
        else:
            commands.append(["uv", "pip", "install", "--python", python_exe, "."])

        return self._execute_commands(commands, "uv")
