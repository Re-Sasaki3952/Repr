"""
Repository processor for SWE-Bench datasets.

This module handles the processing of SWE-Bench parquet data and manages
repository setup, dependency installation, and environment configuration.
"""

import os
import shutil
import sys
from pathlib import Path
from typing import Optional

import pandas as pd

from .config import get_repository_config, create_install_config
from .factory import DependencyManagerFactory
from .logger import get_logger
from .security_utils import SecurityUtils

PYTHON_PATH = "/usr/local/bin/python3.10"


def read_parquet_file(file_path: str) -> list:
    """
    Read parquet file and return data as list of dictionaries.
    
    Args:
        file_path: Path to parquet file
        
    Returns:
        List of dictionaries containing parquet data
    """
    df = pd.read_parquet(file_path)
    return df.to_dict('records')


def clone_repository(repo: str, target_dir: str) -> bool:
    """
    Clone repository to target directory.
    
    Args:
        repo: Repository name in format "owner/repo"
        target_dir: Target directory for cloning
        
    Returns:
        True if successful, False otherwise
    """
    logger = get_logger()

    try:
        # Ensure target directory exists
        os.makedirs(target_dir, exist_ok=True)

        # Clone repository
        repo_url = f"git@github.com:{repo}.git"
        cmd = ["git", "clone", repo_url]
        SecurityUtils.safe_execute(cmd, target_dir, repo_name=repo)

        logger.success(repo, f"Successfully cloned repository")
        return True
    except Exception as e:
        logger.error(repo, f"Failed to clone repository", e)
        return False


def rename_directory(old_name: str, new_name: str) -> bool:
    """
    Rename directory from old_name to new_name.
    
    Args:
        old_name: Current directory name
        new_name: New directory name
        
    Returns:
        True if successful, False otherwise
    """
    logger = get_logger()
    repo_name = Path(new_name).name  # Use the new directory name as context

    try:
        os.rename(old_name, new_name)
        logger.success(repo_name, f"Successfully renamed directory to {new_name}")
        return True
    except Exception as e:
        logger.error(repo_name, f"Failed to rename directory from {old_name} to {new_name}", e)
        return False


def create_virtual_environment(project_path: str, python_path: Optional[str] = None) -> bool:
    """
    Create virtual environment in project directory.
    
    Args:
        project_path: Path to project directory
        python_path: Optional Python executable path
        
    Returns:
        True if successful, False otherwise
    """
    logger = get_logger()
    repo_name = Path(project_path).name

    try:
        if python_path is None:
            raise ValueError("python_path cannot be None. Please provide a valid Python executable path.")

        # Validate paths
        project_dir = SecurityUtils.validate_path(project_path)
        python_exe = SecurityUtils.validate_path(python_path, resolve_symlinks=False)

        venv_path = project_dir / ".venv"

        # Use safe command execution
        cmd = [str(python_exe), "-m", "venv", ".venv"]
        SecurityUtils.safe_execute(cmd, str(project_dir), repo_name=repo_name)

        logger.success(repo_name, f"Successfully created virtual environment at {venv_path}")
        return True
    except Exception as e:
        logger.error(repo_name, f"Failed to create virtual environment", e)
        return False


def get_venv_python_path(project_target_dir: str) -> str:
    """
    Get the virtual environment Python executable path.
    
    Args:
        project_target_dir: Project directory path
        
    Returns:
        Path to virtual environment Python executable
        
    Raises:
        RuntimeError: If virtual environment Python executable not found
    """
    venv_dir = Path(project_target_dir) / ".venv"

    if os.name == 'nt':  # Windows
        python_path = venv_dir / "Scripts" / "python.exe"
    else:  # Unix-like
        python_path = venv_dir / "bin" / "python3"

    # Validate that the virtual environment Python exists
    if not python_path.exists():
        raise RuntimeError(f"Virtual environment Python not found: {python_path}")

    return str(python_path)


def checkout_commit(project_path: str, commit_hash: str) -> bool:
    """
    Checkout to specific commit.
    
    Args:
        project_path: Path to project directory
        commit_hash: Git commit hash to checkout
        
    Returns:
        True if successful, False otherwise
    """
    logger = get_logger()
    repo_name = Path(project_path).name

    try:
        # Validate commit hash format (basic check)
        if not commit_hash or len(commit_hash) < 7 or not all(c in '0123456789abcdef' for c in commit_hash.lower()):
            raise ValueError(f"Invalid commit hash format: {commit_hash}")

        cmd = ["git", "checkout", commit_hash]
        SecurityUtils.safe_execute(cmd, project_path, repo_name=repo_name)

        logger.success(repo_name, f"Successfully checked out to {commit_hash}")
        return True
    except Exception as e:
        logger.error(repo_name, f"Failed to checkout commit {commit_hash}", e)
        return False


def check_current_commit(project_path: str) -> Optional[str]:
    """
    Check the current commit hash of the repository.
    
    Args:
        project_path: Path to project directory
        
    Returns:
        Current commit hash or None if error
    """
    repo_name = Path(project_path).name
    try:
        cmd = ["git", "rev-parse", "HEAD"]
        result = SecurityUtils.safe_execute(cmd, project_path, repo_name=repo_name)
        return result.stdout.strip()
    except Exception as e:
        print(f"[{project_path}] Error getting current commit: {e}")
        return None


def clean_git_history(project_path: str) -> bool:
    """
    Remove future git information including origin and reflog.
    
    Args:
        project_path: Path to project directory
        
    Returns:
        True if successful, False otherwise
    """
    repo_name = Path(project_path).name
    try:
        # Remove origin remote
        cmd1 = ["git", "remote", "remove", "origin"]
        SecurityUtils.safe_execute(cmd1, project_path, repo_name=repo_name)

        # Clear reflog
        cmd2 = ["git", "reflog", "expire", "--expire=now", "--all"]
        SecurityUtils.safe_execute(cmd2, project_path, repo_name=repo_name)

        # Garbage collect to remove unreachable objects
        cmd3 = ["git", "gc", "--prune=now"]
        SecurityUtils.safe_execute(cmd3, project_path, repo_name=repo_name)

        print(f"[{project_path}] Successfully cleaned git history")
        return True
    except Exception as e:
        print(f"[{project_path}] Error cleaning git history: {e}")
        return False


def install_dependencies(project_path: str, repo_name: str, venv_python_path: str) -> bool:
    """
    Install dependencies using unified dependency manager interface.
    
    Args:
        project_path: Path to project directory
        repo_name: Repository name
        venv_python_path: Path to virtual environment Python executable
        
    Returns:
        True if successful, False otherwise
    """
    logger = get_logger()

    try:
        # Validate virtual environment Python path exists
        if not os.path.exists(venv_python_path):
            logger.error(repo_name, f"Virtual environment Python not found: {venv_python_path}")
            return False

        logger.info(repo_name, f"Using Python executable: {venv_python_path}")

        # Get repository configuration
        repo_configs = get_repository_config(venv_python_path=venv_python_path)
        if repo_name not in repo_configs:
            raise KeyError(
                f"No configuration found for repository: {repo_name}. Available repositories: {list(repo_configs.keys())}")
        repo_config = repo_configs[repo_name]

        # Create install configuration
        config = create_install_config(repo_config, venv_python_path)

        # Create appropriate dependency manager
        manager = DependencyManagerFactory.create_manager(
            config.install_type, venv_python_path, project_path
        )

        # Install dependencies
        success = manager.install(config)
        if success:
            logger.success(repo_name, f"Dependencies installed successfully using {config.install_type}")
        return success

    except Exception as e:
        logger.error(repo_name, f"Failed to install dependencies", e)
        return False


def resume_processing(project_target_dir: str, environment_setup_commit: str,
                      base_commit: str, repo: str, venv_python_path: str) -> bool:
    """
    Resume processing based on current state of the repository.
    
    Args:
        project_target_dir: Target project directory
        environment_setup_commit: Environment setup commit hash
        base_commit: Base commit hash
        repo: Repository name
        venv_python_path: Path to virtual environment Python executable
        
    Returns:
        True if successful, False otherwise
    """
    logger = get_logger()
    logger.info(repo, f"Resuming processing for {project_target_dir}")

    # Check if virtual environment exists, if not create it
    venv_path = Path(project_target_dir) / ".venv"
    if not venv_path.exists():
        logger.info(repo, "Virtual environment not found, creating it")
        if not create_virtual_environment(project_target_dir, PYTHON_PATH):
            return False
        # Update venv_python_path after creating virtual environment
        venv_python_path = get_venv_python_path(project_target_dir)

    # Check current commit
    current_commit = check_current_commit(project_target_dir)
    if not current_commit:
        raise RuntimeError(
            f"Failed to get current commit for repository {repo} at {project_target_dir}. Repository may be corrupted or not a git repository.")

    # Case 1: Check if we're at environment_setup_commit
    if current_commit == environment_setup_commit:
        logger.info(repo, "Already at environment setup commit, reinstalling dependencies")
        return install_dependencies(project_target_dir, repo, venv_python_path)

    # Case 2: Check if we're at base_commit
    if current_commit == base_commit:
        logger.info(repo, "Already at base commit, cleaning git history")
        return clean_git_history(project_target_dir)

    # Case 3: We're at a different commit, can't resume properly
    logger.warning(repo, f"Unexpected commit {current_commit}, cannot resume processing")
    return False


def process_parquet_data(parquet_file_path: str, target_base_dir: str = "/Users/zhengyi/swebench-projects",
                         filter_repo: Optional[str] = None) -> None:
    """
    Main function to process parquet data and handle repositories.
    
    Args:
        parquet_file_path: Path to parquet file
        target_base_dir: Base directory for project setup
        filter_repo: Optional repository filter
    """
    # Read parquet file
    data_rows = read_parquet_file(parquet_file_path)

    logger = get_logger()

    # Filter rows by repo if specified
    if filter_repo:
        data_rows = [row for row in data_rows if row['repo'] == filter_repo]
        logger.info(filter_repo, f"Filtered to {len(data_rows)} rows for repo: {filter_repo}")

    # Process each row
    for i, row in enumerate(data_rows):
        # Extract required fields - fail fast if any are missing
        try:
            repo = row['repo']
            instance_id = row['instance_id']
            environment_setup_commit = row['environment_setup_commit']
            base_commit = row['base_commit']
        except KeyError as e:
            raise KeyError(f"Missing required field {e} in row {i + 1}: {row}")
            continue

        print(f"\n{'=' * 60}")  # Visual separator
        logger.info(repo, f"Processing row {i + 1}/{len(data_rows)} - Instance: {instance_id}")
        logger.debug(repo, f"Environment setup commit: {environment_setup_commit}")
        logger.debug(repo, f"Base commit: {base_commit}")

        # Create target directory for this project
        project_target_dir = os.path.join(target_base_dir, instance_id)

        # Check if project directory already exists (resuming)
        if os.path.exists(project_target_dir):
            logger.info(repo, f"Directory {project_target_dir} already exists, checking resume state")

            # Get the virtual environment path
            venv_python_path = get_venv_python_path(project_target_dir)

            # Try to resume processing
            if resume_processing(project_target_dir, environment_setup_commit, base_commit, repo, venv_python_path):
                logger.success(repo, f"Successfully resumed processing for instance {instance_id}")
                continue
            else:
                logger.warning(repo, f"Failed to resume processing for instance {instance_id}, starting fresh")
                # Remove the existing directory to start fresh
                shutil.rmtree(project_target_dir, ignore_errors=True)

        # Clone repository
        if not clone_repository(repo, target_base_dir):
            continue

        # Get the actual cloned directory name (usually repo name)
        repo_name = repo.split('/')[-1]
        cloned_repo_path = os.path.join(target_base_dir, repo_name)

        # Rename to instance_id
        if not rename_directory(cloned_repo_path, project_target_dir):
            continue

        # Create virtual environment
        if not create_virtual_environment(project_target_dir, PYTHON_PATH):
            continue

        # Get virtual environment Python path
        venv_python_path = get_venv_python_path(project_target_dir)

        # Checkout to environment setup commit
        if not checkout_commit(project_target_dir, environment_setup_commit):
            continue

        # Install dependencies
        if not install_dependencies(project_target_dir, repo, venv_python_path):
            continue

        # Checkout to base commit
        if not checkout_commit(project_target_dir, base_commit):
            continue

        # Clean git history
        if not clean_git_history(project_target_dir):
            continue

        logger.success(repo, f"Successfully processed repository for instance {instance_id}")


if __name__ == "__main__":
    import argparse

    # Default parquet file path
    parquet_file_path = "data/test-00000-of-00001.parquet"

    # Check if file exists
    if not os.path.exists(parquet_file_path):
        print(f"Parquet file not found: {parquet_file_path}")
        sys.exit(1)

    # Parse command line arguments
    parser = argparse.ArgumentParser(description="Process SWE-Bench repository data")
    parser.add_argument("--repo", help="Filter by specific repository name")
    args = parser.parse_args()

    # Process the data
    process_parquet_data(parquet_file_path, filter_repo=args.repo)
