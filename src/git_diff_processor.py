"""
Git diff processor for applying and reverting patches in SWE-bench reproduction workflow.

This module provides functionality to:
1. Parse git diff files to extract affected file paths
2. Backup affected files before applying changes
3. Apply git diffs using multiple fallback strategies (git apply, patch)
4. Restore backed up files after testing

Usage:
    processor = GitDiffProcessor(project_root)
    with processor.apply_diff(diff_content) as applied:
        if applied:
            # Execute tests here
            pass
        # Files are automatically restored
"""

import logging
import os
import re
import shutil
import subprocess
import tempfile
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Optional, Set


@dataclass
class FileBackup:
    """Information about a backed up file."""
    original_path: Path
    backup_path: Path
    exists: bool
    permissions: Optional[int] = None


class GitDiffProcessorError(Exception):
    """Base exception for GitDiffProcessor errors."""
    pass


class DiffParseError(GitDiffProcessorError):
    """Exception raised when diff parsing fails."""
    pass


class DiffApplyError(GitDiffProcessorError):
    """Exception raised when diff application fails."""
    pass


class BackupError(GitDiffProcessorError):
    """Exception raised when backup operations fail."""
    pass


class GitDiffProcessor:
    """
    Processor for applying and reverting git diffs with automatic backup/restore.
    
    This class provides a safe way to apply git diffs to a project directory
    with automatic backup and restore capabilities using context managers.
    """

    # Git apply commands to try in order (following swebench strategy)
    GIT_APPLY_COMMANDS = [
        ["git", "apply", "--verbose"],
        ["git", "apply", "--verbose", "--reject"],
        ["patch", "--batch", "--fuzz=5", "-p1", "-i"]
    ]

    def __init__(self, project_root: str):
        """
        Initialize GitDiffProcessor.
        
        Args:
            project_root: Path to the project root directory
        """
        self.project_root = Path(project_root).resolve()
        if not self.project_root.exists():
            raise GitDiffProcessorError(f"Project root does not exist: {self.project_root}")
        if not self.project_root.is_dir():
            raise GitDiffProcessorError(f"Project root is not a directory: {self.project_root}")

        self.logger = logging.getLogger(__name__)
        self.backup_dir: Optional[Path] = None
        self.backups: Dict[str, FileBackup] = {}

    def _parse_diff_files(self, diff_content: str) -> Set[str]:
        """
        Parse git diff content to extract affected file paths.
        
        Args:
            diff_content: The git diff content as string
            
        Returns:
            Set of relative file paths affected by the diff
            
        Raises:
            DiffParseError: If diff parsing fails
        """
        if not diff_content.strip():
            raise DiffParseError("Empty diff content")

        file_paths = set()

        # Match lines like: diff --git a/path/to/file b/path/to/file
        diff_pattern = r'^diff --git a/(.+?) b/(.+?)$'

        for line in diff_content.split('\n'):
            line = line.strip()
            if line.startswith('diff --git'):
                match = re.match(diff_pattern, line)
                if match:
                    # Usually a/ and b/ paths are the same, use the 'a' path
                    # but handle renames by taking both
                    path_a = match.group(1)
                    path_b = match.group(2)
                    file_paths.add(path_a)
                    if path_a != path_b:
                        file_paths.add(path_b)

        if not file_paths:
            # Try alternative parsing for different diff formats
            # Match lines like: --- a/path/to/file
            for line in diff_content.split('\n'):
                line = line.strip()
                if line.startswith('--- a/'):
                    path = line[6:]  # Remove '--- a/'
                    if path and path != '/dev/null':
                        file_paths.add(path)
                elif line.startswith('+++ b/'):
                    path = line[6:]  # Remove '+++ b/'
                    if path and path != '/dev/null':
                        file_paths.add(path)

        if not file_paths:
            raise DiffParseError("Could not extract file paths from diff")

        self.logger.info(f"Parsed {len(file_paths)} files from diff: {file_paths}")
        return file_paths

    def _create_backup_dir(self) -> Path:
        """Create a temporary directory for backups."""
        if self.backup_dir is None:
            self.backup_dir = Path(tempfile.mkdtemp(prefix="git_diff_backup_"))
            self.logger.info(f"Created backup directory: {self.backup_dir}")
        return self.backup_dir

    def _backup_files(self, file_paths: Set[str]) -> None:
        """
        Backup files that will be affected by the diff.
        
        Args:
            file_paths: Set of relative file paths to backup
            
        Raises:
            BackupError: If backup operations fail
        """
        backup_dir = self._create_backup_dir()

        for rel_path in file_paths:
            original_path = self.project_root / rel_path

            # Create backup path maintaining directory structure
            backup_path = backup_dir / rel_path
            backup_path.parent.mkdir(parents=True, exist_ok=True)

            try:
                if original_path.exists():
                    # File exists, copy it
                    shutil.copy2(original_path, backup_path)
                    permissions = original_path.stat().st_mode

                    backup = FileBackup(
                        original_path=original_path,
                        backup_path=backup_path,
                        exists=True,
                        permissions=permissions
                    )
                    self.logger.debug(f"Backed up existing file: {original_path}")
                else:
                    # File doesn't exist, just record that fact
                    backup = FileBackup(
                        original_path=original_path,
                        backup_path=backup_path,
                        exists=False
                    )
                    self.logger.debug(f"Recorded non-existing file: {original_path}")

                self.backups[rel_path] = backup

            except (OSError, IOError) as e:
                raise BackupError(f"Failed to backup {original_path}: {e}")

        self.logger.info(f"Successfully backed up {len(self.backups)} files")

    def _apply_diff_with_fallback(self, diff_content: str) -> bool:
        """
        Apply git diff using multiple fallback strategies.
        
        Args:
            diff_content: The git diff content to apply
            
        Returns:
            True if diff was applied successfully, False otherwise
            
        Raises:
            DiffApplyError: If all application strategies fail
        """
        # Write diff content to temporary file
        diff_file = self.backup_dir / "patch.diff"
        try:
            with open(diff_file, 'w', encoding='utf-8') as f:
                f.write(diff_content)
        except IOError as e:
            raise DiffApplyError(f"Failed to write diff file: {e}")

        # Try each application strategy
        last_error = None
        for i, cmd_template in enumerate(self.GIT_APPLY_COMMANDS):
            try:
                # Prepare command
                if cmd_template[0] == "git":
                    cmd = cmd_template + [str(diff_file)]
                else:  # patch command
                    cmd = cmd_template + [str(diff_file)]

                self.logger.debug(f"Trying strategy {i + 1}: {' '.join(cmd)}")

                # Execute command in project root
                result = subprocess.run(
                    cmd,
                    cwd=self.project_root,
                    capture_output=True,
                    text=True,
                    timeout=60  # 60 second timeout
                )

                if result.returncode == 0:
                    self.logger.info(f"Successfully applied diff using strategy {i + 1}: {' '.join(cmd)}")
                    self.logger.debug(f"Command output: {result.stdout}")
                    return True
                else:
                    error_msg = f"Strategy {i + 1} failed: {result.stderr}"
                    self.logger.warning(error_msg)
                    last_error = error_msg

            except subprocess.TimeoutExpired:
                error_msg = f"Strategy {i + 1} timed out"
                self.logger.warning(error_msg)
                last_error = error_msg
            except FileNotFoundError:
                error_msg = f"Strategy {i + 1} failed: Command not found - {cmd_template[0]}"
                self.logger.warning(error_msg)
                last_error = error_msg
            except Exception as e:
                error_msg = f"Strategy {i + 1} failed with exception: {e}"
                self.logger.warning(error_msg)
                last_error = error_msg

        # All strategies failed
        raise DiffApplyError(f"All diff application strategies failed. Last error: {last_error}")

    def _restore_files(self) -> None:
        """
        Restore all backed up files to their original locations.
        
        Raises:
            BackupError: If restore operations fail
        """
        if not self.backups:
            self.logger.debug("No files to restore")
            return

        restored_count = 0
        failed_restorations = []

        for rel_path, backup in self.backups.items():
            try:
                if backup.exists:
                    # File existed before, restore it
                    shutil.copy2(backup.backup_path, backup.original_path)
                    if backup.permissions is not None:
                        os.chmod(backup.original_path, backup.permissions)
                    self.logger.debug(f"Restored file: {backup.original_path}")
                else:
                    # File didn't exist before, remove it if it was created
                    if backup.original_path.exists():
                        backup.original_path.unlink()
                        self.logger.debug(f"Removed created file: {backup.original_path}")
                    else:
                        self.logger.debug(f"File was not created: {backup.original_path}")

                restored_count += 1

            except (OSError, IOError) as e:
                error_msg = f"Failed to restore {backup.original_path}: {e}"
                self.logger.error(error_msg)
                failed_restorations.append(error_msg)

        self.logger.info(f"Restored {restored_count} files")

        if failed_restorations:
            raise BackupError(f"Some files could not be restored: {failed_restorations}")

    def _cleanup_backup_dir(self) -> None:
        """Clean up the temporary backup directory."""
        if self.backup_dir and self.backup_dir.exists():
            try:
                shutil.rmtree(self.backup_dir)
                self.logger.debug(f"Cleaned up backup directory: {self.backup_dir}")
                self.backup_dir = None
            except OSError as e:
                self.logger.warning(f"Failed to cleanup backup directory {self.backup_dir}: {e}")

    @contextmanager
    def apply_diff(self, diff_content: str):
        """
        Context manager for safely applying and reverting git diffs.
        
        This method:
        1. Parses the diff to identify affected files
        2. Backs up the affected files
        3. Applies the diff using fallback strategies
        4. Yields control to the caller for testing
        5. Automatically restores files when exiting (even on exceptions)
        
        Args:
            diff_content: The git diff content to apply
            
        Yields:
            bool: True if diff was applied successfully, False otherwise
            
        Example:
            processor = GitDiffProcessor("/path/to/project")
            with processor.apply_diff(diff_content) as applied:
                if applied:
                    # Run tests here
                    result = run_tests()
                else:
                    print("Failed to apply diff")
        """
        diff_applied = False
        try:
            # Parse diff to get affected files
            file_paths = self._parse_diff_files(diff_content)

            # Backup affected files
            self._backup_files(file_paths)

            # Apply diff with fallback strategies
            diff_applied = self._apply_diff_with_fallback(diff_content)

            # Yield control to caller
            yield diff_applied

        except (DiffParseError, BackupError, DiffApplyError) as e:
            self.logger.error(f"Error during diff application: {e}")
            yield False

        finally:
            # Always restore files and cleanup, even on exceptions
            try:
                self._restore_files()
            except BackupError as e:
                self.logger.error(f"Critical error during file restoration: {e}")
                # Don't re-raise here as it would mask the original exception

            try:
                self._cleanup_backup_dir()
            except Exception as e:
                self.logger.warning(f"Error during cleanup: {e}")

            # Reset state
            self.backups.clear()
