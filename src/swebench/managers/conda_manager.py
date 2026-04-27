"""
Conda dependency manager implementation.

This module implements the conda package manager interface,
converting conda environments to pip installations.
"""

from typing import List

from ..config import InstallConfig
from ..dependency_manager import DependencyManager
from ..security_utils import SecurityUtils
from ..logger import get_logger


def parse_conda_env_file(env_file_path: str) -> List[str]:
    """
    Parse conda environment file and extract pip installable dependencies.
    
    Args:
        env_file_path: Path to conda environment file
        
    Returns:
        List of pip-installable package names
    """
    try:
        import yaml
        env_path = SecurityUtils.validate_path(env_file_path)

        with open(env_path, 'r', encoding='utf-8') as f:
            env_data = yaml.safe_load(f)

        if 'dependencies' not in env_data:
            raise KeyError(f"Missing 'dependencies' field in conda environment file: {env_path}")
        dependencies = env_data['dependencies']
        pip_dependencies = []

        for dep in dependencies:
            # Handle pip dependencies section
            if isinstance(dep, dict) and 'pip' in dep:
                pip_dependencies.extend(dep['pip'])
            # Handle conda dependencies that can be installed via pip
            elif isinstance(dep, str):
                # Skip commented out dependencies
                if not dep.startswith('#'):
                    # Remove inline comments
                    dep = dep.split('#')[0].strip()
                    if dep and dep != 'pip':
                        # For simplicity, we'll try to install most conda packages via pip
                        # Most packages on conda-forge are also available on PyPI
                        pip_dependencies.append(dep)

        return pip_dependencies
    except Exception as e:
        print(f"Error parsing conda environment file: {e}")
        return []


class CondaManager(DependencyManager):
    """Conda dependency manager (converts to pip)"""

    def install(self, config: InstallConfig) -> bool:
        """
        Install dependencies using conda environment file (converted to pip).
        
        Args:
            config: Installation configuration
            
        Returns:
            True if installation successful, False otherwise
        """
        commands = []
        python_exe = str(self.python_path)

        env_file = config.env_file or "environment.yml"
        env_file_path = self.project_path / env_file

        logger = get_logger()
        
        if env_file_path.exists():
            logger.info("conda", f"Parsing conda environment file: {env_file_path}")
            pip_deps = parse_conda_env_file(str(env_file_path))
            if pip_deps:
                # Create pip install commands with batches
                batch_size = 20
                for i in range(0, len(pip_deps), batch_size):
                    batch = pip_deps[i:i + batch_size]
                    escaped_packages = [SecurityUtils.escape_command_arg(pkg) for pkg in batch]
                    cmd = [python_exe, "-m", "pip", "install"] + escaped_packages
                    commands.append(cmd)
                logger.info("conda", f"Found {len(pip_deps)} dependencies to install via pip")
            else:
                logger.warning("conda", "No pip-installable dependencies found in conda environment file")
        else:
            logger.warning("conda", f"Conda environment file not found: {env_file_path}")
            commands.append([python_exe, "-m", "pip", "install", "-e", "."])

        return self._execute_commands(commands, "conda")
