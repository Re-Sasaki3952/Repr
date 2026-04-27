"""
Abstract base class for dependency managers.

This module defines the abstract interface that all dependency managers
must implement.
"""

from abc import ABC, abstractmethod
from typing import List

from .config import InstallConfig
from .security_utils import SecurityUtils
from .logger import get_logger


class DependencyManager(ABC):
    """Abstract base class for dependency managers"""

    def __init__(self, python_path: str, project_path: str):
        """
        Initialize dependency manager.
        
        Args:
            python_path: Path to Python executable
            project_path: Path to project directory
        """
        self.python_path = SecurityUtils.validate_path(python_path, resolve_symlinks=False)
        self.project_path = SecurityUtils.validate_path(project_path)

    @abstractmethod
    def install(self, config: InstallConfig) -> bool:
        """
        Install dependencies based on configuration.
        
        Args:
            config: Installation configuration
            
        Returns:
            True if installation successful, False otherwise
        """
        pass

    def _execute_commands(self, commands: List[List[str]], repo_name: str) -> bool:
        """
        Execute installation commands safely with enhanced logging.
        
        Args:
            commands: List of command lists to execute
            repo_name: Repository name for logging
            
        Returns:
            True if all commands successful, False otherwise
        """
        logger = get_logger()
        
        for cmd in commands:
            try:
                # Safe execution with enhanced logging
                SecurityUtils.safe_execute(cmd, str(self.project_path), repo_name=repo_name)
            except Exception as e:
                logger.error(repo_name, f"Dependency installation failed", e)
                return False
        return True
