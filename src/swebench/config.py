"""
Configuration management for dependency installation.

This module defines configuration classes and repository-specific
installation configurations.
"""

from dataclasses import dataclass
from typing import List, Dict, Any


@dataclass
class InstallConfig:
    """Configuration for dependency installation"""
    install_type: str
    packages: List[str] = None
    requirements_files: List[str] = None
    install_commands: List[str] = None
    env_file: str = None
    sync: bool = False
    pip_fallback: str = None
    setup_install: str = None

    def __post_init__(self):
        if self.packages is None:
            self.packages = []
        if self.requirements_files is None:
            self.requirements_files = []
        if self.install_commands is None:
            self.install_commands = []


def get_repository_config(venv_python_path: str) -> Dict[str, Dict[str, Any]]:
    """
    Get repository-specific installation configurations.
    
    Returns:
        Dictionary mapping repository names to their configurations
    """
    return {
        "django/django": {
            "type": "pip",
            "install": [
                f"{venv_python_path} -m pip install .",
                f"{venv_python_path} -m pip install -r tests/requirements/py3.txt"
            ]
        },
        "matplotlib/matplotlib": {
            "type": "pip",
            "install": [
                f"{venv_python_path} -m pip install -r requirements/dev/dev-requirements.txt",
                f"{venv_python_path} -m pip install ninja>=1.8.2"
            ]
        },
        "sympy/sympy": {
            "type": "smart",
            "pip_fallback": f"{venv_python_path} -m pip install -r requirements-dev.txt",
            "setup_install": f"{venv_python_path} setup.py install"
        },
        "sphinx-doc/sphinx": {
            "type": "pip",
            "install": f"{venv_python_path} -m pip install -e ."
        },
        "scikit-learn/scikit-learn": {
            "type": "pip",
            "packages": ["wheel", "numpy", "scipy", "cython", "meson-python", "ninja"]
        },
        "pytest-dev/pytest": {
            "type": "pip",
            "install": f"{venv_python_path} -m pip install -e .[dev]"
        },
        "pylint-dev/pylint": {
            "type": "pip",
            "install": [
                f"{venv_python_path} -m pip install -r requirements_test_min.txt",
                f"{venv_python_path} -m pip install -e ."
            ]
        },
        "pydata/xarray": {
            "type": "conda",
            "env_file": "ci/requirements/environment.yml"
        },
        "psf/requests": {
            "type": "pip",
            "install": [
                f"{venv_python_path} -m pip install -r requirements-dev.txt",
                f"{venv_python_path} -m pip install ."
            ]
        },
        "pallets/flask": {
            "type": "uv",
            "sync": True
        },
        "mwaskom/seaborn": {
            "type": "pip",
            "install": f"{venv_python_path} -m pip install .[dev]"
        }
    }


def create_install_config(repo_config: Dict[str, Any], venv_python_path: str) -> InstallConfig:
    """
    Create InstallConfig from repository configuration.
    
    Args:
        repo_config: Repository-specific configuration
        venv_python_path: Path to virtual environment Python executable
        
    Returns:
        InstallConfig instance
    """
    if "type" not in repo_config:
        raise KeyError(f"Missing required 'type' field in repository configuration: {repo_config}")
    install_type = repo_config["type"]

    config = InstallConfig(install_type=install_type)

    if "install" in repo_config:
        install_value = repo_config["install"]
        config.install_commands = install_value if isinstance(install_value, list) else [install_value]

    if "requirements" in repo_config:
        req_value = repo_config["requirements"]
        config.requirements_files = req_value if isinstance(req_value, list) else [req_value]

    if "packages" in repo_config:
        config.packages = repo_config["packages"]

    if "env_file" in repo_config:
        config.env_file = repo_config["env_file"]

    if "sync" in repo_config:
        config.sync = repo_config["sync"]

    if "pip_fallback" in repo_config:
        config.pip_fallback = repo_config["pip_fallback"]

    if "setup_install" in repo_config:
        config.setup_install = repo_config["setup_install"]

    return config
