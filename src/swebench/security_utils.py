"""
Security utilities for safe command execution and path validation.

This module provides security utilities to prevent common vulnerabilities
like command injection and path traversal attacks.
"""

import subprocess
import traceback
from pathlib import Path
from typing import List, Optional

from .logger import get_logger


class SecurityUtils:
    """Security utilities for safe command execution"""

    @staticmethod
    def validate_path(path: str, resolve_symlinks: bool = True) -> Path:
        """
        Validate and normalize file path.
        
        Args:
            path: Path string to validate
            resolve_symlinks: Whether to resolve symbolic links (default: True)
            
        Returns:
            Normalized Path object
            
        Raises:
            ValueError: If path is invalid or doesn't exist
        """
        try:
            path_obj = Path(path)
            if resolve_symlinks:
                normalized = path_obj.resolve()
            else:
                normalized = path_obj
                # If the path doesn't exist, try resolving symlinks as a fallback
                if not normalized.exists():
                    normalized = path_obj.resolve()
            
            if not normalized.exists():
                raise FileNotFoundError(f"Path does not exist: {path}")
            return normalized
        except (OSError, ValueError) as e:
            raise ValueError(f"Invalid path: {path}") from e

    @staticmethod
    def escape_command_arg(arg: str) -> str:
        """
        Escape command line argument to prevent injection.
        
        Args:
            arg: Command argument to escape
            
        Returns:
            Escaped argument string
        """
        import shlex
        return shlex.quote(str(arg))

    @staticmethod
    def safe_execute(cmd: List[str], cwd: str, timeout: int = 300, 
                    repo_name: str = "system") -> subprocess.CompletedProcess:
        """
        Safely execute command with enhanced error handling and logging.
        
        Args:
            cmd: Command list to execute (no shell=True for security)
            cwd: Working directory
            timeout: Command timeout in seconds
            repo_name: Repository name for logging context
            
        Returns:
            CompletedProcess result
            
        Raises:
            RuntimeError: On command timeout or execution failure
        """
        logger = get_logger()
        
        try:
            # Validate working directory
            work_dir = SecurityUtils.validate_path(cwd)
            
            # Log command start
            logger.command_start(repo_name, cmd)
            
            # Execute with shell=False for security
            result = subprocess.run(
                cmd,
                cwd=str(work_dir),
                capture_output=True,
                text=True,
                check=True,
                timeout=timeout
            )
            
            # Log successful execution
            logger.command_success(repo_name, cmd)
            return result
            
        except subprocess.TimeoutExpired as e:
            timeout_error = RuntimeError(f"Command timeout after {timeout}s: {' '.join(cmd)}")
            timeout_error.__cause__ = e
            logger.command_error(repo_name, cmd, timeout_error)
            raise timeout_error
            
        except subprocess.CalledProcessError as e:
            # Create detailed error with sanitized output
            error_details = []
            if e.stdout:
                error_details.append(f"STDOUT: {e.stdout[:300]}...")
            if e.stderr:
                error_details.append(f"STDERR: {e.stderr[:300]}...")
            
            detailed_msg = f"Command failed with exit code {e.returncode}"
            if error_details:
                detailed_msg += f": {' | '.join(error_details)}"
            
            command_error = RuntimeError(detailed_msg)
            command_error.__cause__ = e
            logger.command_error(repo_name, cmd, command_error)
            raise command_error
            
        except Exception as e:
            # Handle unexpected errors
            unexpected_error = RuntimeError(f"Unexpected error executing command: {' '.join(cmd[:2])}...")
            unexpected_error.__cause__ = e
            logger.command_error(repo_name, cmd, unexpected_error)
            raise unexpected_error
