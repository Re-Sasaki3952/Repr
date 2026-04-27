"""
Smart dependency manager implementation.

This module implements a smart dependency manager that can choose between
different installation strategies based on project characteristics.
"""

import os
from pathlib import Path

from ..config import InstallConfig
from ..dependency_manager import DependencyManager
from ..security_utils import SecurityUtils


class SmartManager(DependencyManager):
    """Smart dependency manager that chooses installation strategy"""

    def install(self, config: InstallConfig) -> bool:
        """
        Install dependencies using smart strategy selection.
        
        Args:
            config: Installation configuration
            
        Returns:
            True if installation successful, False otherwise
        """
        commands = []
        python_exe = str(self.python_path)
        
        # For sympy/sympy: check if requirements-dev.txt exists
        if config.pip_fallback and config.setup_install:
            requirements_path = self.project_path / "requirements-dev.txt"
            
            if requirements_path.exists():
                # Use pip installation
                commands.append([python_exe, "-m", "pip", "install", "-r", "requirements-dev.txt"])
            else:
                # Use setup.py installation
                commands.append([python_exe, "setup.py", "install"])
        else:
            # Fallback to default setup.py install if no specific config
            commands.append([python_exe, "setup.py", "install"])

        return self._execute_commands(commands, "smart")