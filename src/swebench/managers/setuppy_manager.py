"""
Setup.py dependency manager implementation.

This module implements the setup.py installation interface.
"""

from ..config import InstallConfig
from ..dependency_manager import DependencyManager
from ..security_utils import SecurityUtils


class SetupPyManager(DependencyManager):
    """Setup.py dependency manager"""

    def install(self, config: InstallConfig) -> bool:
        """
        Install dependencies using python setup.py install.
        
        Args:
            config: Installation configuration
            
        Returns:
            True if installation successful, False otherwise
        """
        commands = []
        python_exe = str(self.python_path)

        if config.install_commands:
            # Parse existing string commands into safe command lists
            for cmd_str in config.install_commands:
                if cmd_str.strip():
                    # Convert string command to list for safe execution
                    parts = cmd_str.split()
                    commands.append(parts)
        else:
            # Default to setup.py install
            commands.append([python_exe, "setup.py", "install"])

        return self._execute_commands(commands, "setup.py")