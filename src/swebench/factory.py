"""
Factory for creating dependency managers.

This module implements the factory pattern to create appropriate
dependency managers based on the installation type.
"""

from .dependency_manager import DependencyManager
from .managers import PipManager, CondaManager, UvManager, SetupPyManager, SmartManager


class DependencyManagerFactory:
    """Factory for creating dependency managers"""
    
    @staticmethod
    def create_manager(install_type: str, python_path: str, project_path: str) -> DependencyManager:
        """
        Create appropriate dependency manager.
        
        Args:
            install_type: Type of dependency manager (pip, conda, uv, setup.py, smart)
            python_path: Path to Python executable
            project_path: Path to project directory
            
        Returns:
            Appropriate dependency manager instance
            
        Raises:
            ValueError: If install_type is not supported
        """
        managers = {
            "pip": PipManager,
            "conda": CondaManager,
            "uv": UvManager,
            "setup.py": SetupPyManager,
            "smart": SmartManager
        }
        
        manager_class = managers.get(install_type.lower())
        if not manager_class:
            raise ValueError(f"Unsupported dependency manager: {install_type}")
        
        return manager_class(python_path, project_path)