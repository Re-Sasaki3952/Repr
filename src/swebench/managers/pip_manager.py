"""
Pip dependency manager implementation.

This module implements the pip package manager interface.
"""

from ..config import InstallConfig
from ..dependency_manager import DependencyManager
from ..security_utils import SecurityUtils


class PipManager(DependencyManager):
    """Pip dependency manager"""

    def install(self, config: InstallConfig) -> bool:
        """
        Install dependencies using pip.
        
        Args:
            config: Installation configuration
            
        Returns:
            True if installation successful, False otherwise
        """
        from ..logger import get_logger
        logger = get_logger()
        
        commands = []
        python_exe = str(self.python_path)
        
        # Log the Python executable being used for debugging
        logger.info("pip", f"Using Python executable for pip install: {python_exe}")
        
        # Validate Python executable exists
        import os
        if not os.path.exists(python_exe):
            logger.error("pip", f"Python executable not found: {python_exe}")
            return False

        if config.install_commands:
            # Parse existing string commands into safe command lists
            for cmd_str in config.install_commands:
                if cmd_str.strip():
                    # Convert string command to list for safe execution
                    parts = cmd_str.split()
                    commands.append(parts)
        elif config.requirements_files:
            for req_file in config.requirements_files:
                req_path = SecurityUtils.escape_command_arg(req_file)
                commands.append([python_exe, "-m", "pip", "install", "-r", req_path])
        elif config.packages:
            # Install packages in batches
            batch_size = 20  # Smaller batches for better error handling
            for i in range(0, len(config.packages), batch_size):
                batch = config.packages[i:i + batch_size]
                escaped_packages = [SecurityUtils.escape_command_arg(pkg) for pkg in batch]
                cmd = [python_exe, "-m", "pip", "install"] + escaped_packages
                commands.append(cmd)
        else:
            # Default install
            commands.append([python_exe, "-m", "pip", "install", "."])

        return self._execute_commands(commands, "pip")
