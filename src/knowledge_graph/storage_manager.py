import logging
from pathlib import Path
from typing import Dict, List, Any, Iterator, Optional

from .storage_backends import StorageBackend, JSONStorageBackend, MessagePackStorageBackend


class StorageManager:
    """Manager for storage backends with configuration support"""

    # Singleton instance
    _instance: Optional['StorageManager'] = None
    _initialized: bool = False

    # Storage backend registry
    _backends: Dict[str, StorageBackend] = {
        'json': JSONStorageBackend(),
    }

    def __new__(cls, backend_type: str = 'json'):
        """Singleton pattern implementation"""
        if cls._instance is None:
            cls._instance = super(StorageManager, cls).__new__(cls)
        return cls._instance

    def __init__(self, backend_type: str = 'json'):
        """
        Initialize storage manager with specified backend type
        
        Args:
            backend_type (str): Type of storage backend ('json' or 'msgpack')
        """
        # Only initialize once (singleton pattern)
        if self._initialized:
            return

        self.backend_type = backend_type
        self.logger = logging.getLogger(__name__)

        # Initialize MessagePack backend if requested
        if backend_type == 'msgpack':
            try:
                self._backends['msgpack'] = MessagePackStorageBackend()
            except ImportError as e:
                self.logger.error(f"Failed to initialize MessagePack backend: {e}")
                self.logger.warning("Falling back to JSON storage")
                self.backend_type = 'json'

        # Get the backend instance
        self.backend = self._backends[self.backend_type]
        self.logger.info(f"Using storage backend: {self.backend_type}")

        # Mark as initialized
        self._initialized = True

    def set_backend_type(self, backend_type: str):
        """
        Change the backend type for the singleton instance
        
        Args:
            backend_type (str): New backend type ('json' or 'msgpack')
        """
        if backend_type == self.backend_type:
            return  # No change needed

        self.backend_type = backend_type

        # Initialize MessagePack backend if requested and not available
        if backend_type == 'msgpack' and 'msgpack' not in self._backends:
            try:
                self._backends['msgpack'] = MessagePackStorageBackend()
            except ImportError as e:
                self.logger.error(f"Failed to initialize MessagePack backend: {e}")
                self.logger.warning("Falling back to JSON storage")
                self.backend_type = 'json'

        # Update the backend instance
        self.backend = self._backends[self.backend_type]
        self.logger.info(f"Switched to storage backend: {self.backend_type}")

    @classmethod
    def register_backend(cls, name: str, backend: StorageBackend):
        """Register a new storage backend"""
        cls._backends[name] = backend

    @classmethod
    def get_available_backends(cls) -> List[str]:
        """Get list of available backend names"""
        return list(cls._backends.keys())

    def save_structure(self, data: Dict[str, Any], file_path: Path) -> None:
        """
        Save structure data using the configured backend
        
        Args:
            data: Structure data to save
            file_path: Base file path (without extension)
        """
        self.logger.debug(f"Saving structure to {file_path} using {self.backend_type}")
        self.backend.save_structure(data, file_path)

    def load_structure(self, file_path: Path) -> Dict[str, Any]:
        """
        Load structure data using the configured backend
        
        Args:
            file_path: Base file path (without extension)
            
        Returns:
            Loaded structure data
        """
        # Auto-detect format if current backend file doesn't exist
        current_file = self.get_structure_file_path(file_path)
        if not current_file.exists():
            detected_backend = self._detect_structure_format(file_path)
            if detected_backend and detected_backend != self.backend_type:
                self.logger.info(f"Auto-detected format: {detected_backend} for {file_path}")
                return self._backends[detected_backend].load_structure(file_path)

        self.logger.debug(f"Loading structure from {file_path} using {self.backend_type}")
        return self.backend.load_structure(file_path)

    def save_tags(self, tags: List[Dict[str, Any]], file_path: Path) -> None:
        """
        Save tags data using the configured backend
        
        Args:
            tags: List of tag data to save
            file_path: Base file path (without extension)
        """
        self.logger.debug(f"Saving tags to {file_path} using {self.backend_type}")
        self.backend.save_tags(tags, file_path)

    def load_tags(self, file_path: Path) -> Iterator[Dict[str, Any]]:
        """
        Load tags data using the configured backend
        
        Args:
            file_path: Base file path (without extension)
            
        Yields:
            Individual tag data dictionaries
        """
        # Auto-detect format if current backend file doesn't exist
        current_file = self.get_tags_file_path(file_path)
        if not current_file.exists():
            detected_backend = self._detect_tags_format(file_path)
            if detected_backend and detected_backend != self.backend_type:
                self.logger.info(f"Auto-detected format: {detected_backend} for {file_path}")
                yield from self._backends[detected_backend].load_tags(file_path)
                return

        self.logger.debug(f"Loading tags from {file_path} using {self.backend_type}")
        yield from self.backend.load_tags(file_path)

    def get_file_extension(self) -> str:
        """Get the file extension for the current backend"""
        return self.backend.get_file_extension()

    def get_structure_file_path(self, base_path: Path) -> Path:
        """
        Get the actual file path for structure data
        
        Args:
            base_path: Base file path
            
        Returns:
            Path with appropriate extension for the backend
        """
        return base_path.with_suffix(self.get_file_extension())

    def get_tags_file_path(self, base_path: Path) -> Path:
        """
        Get the actual file path for tags data
        
        Args:
            base_path: Base file path
            
        Returns:
            Path with appropriate extension for the backend
        """
        if self.backend_type == 'json':
            return base_path.with_suffix('.jsonl')
        elif self.backend_type == 'msgpack':
            return base_path.with_suffix('.msgpack')
        else:
            return base_path.with_suffix(self.get_file_extension())

    def _detect_structure_format(self, base_path: Path) -> str:
        """
        Auto-detect structure file format
        
        Args:
            base_path: Base file path
            
        Returns:
            Detected backend name or None
        """
        # Check for msgpack format first
        msgpack_file = base_path.with_suffix('.msgpack')
        if msgpack_file.exists():
            return 'msgpack'

        # Check for JSON format
        json_file = base_path.with_suffix('.json')
        if json_file.exists():
            return 'json'

        return None

    def _detect_tags_format(self, base_path: Path) -> str:
        """
        Auto-detect tags file format
        
        Args:
            base_path: Base file path
            
        Returns:
            Detected backend name or None
        """
        # Check for msgpack format first
        msgpack_file = base_path.with_suffix('.msgpack')
        if msgpack_file.exists() and base_path.name == 'tags':
            return 'msgpack'

        # Check for JSONL format
        jsonl_file = base_path.with_suffix('.jsonl')
        if jsonl_file.exists():
            return 'json'

        return None


def get_storage_manager(backend_type: str = None) -> StorageManager:
    """
    Get the singleton storage manager instance
    
    Args:
        backend_type (str, optional): Backend type to use. If None, uses configured default.
                                    If the singleton exists with a different backend, it will be switched.
    
    Returns:
        StorageManager: The singleton instance
    """
    # Import here to avoid circular imports
    from ..config import STORAGE_BACKEND

    # Use configured default if not specified
    if backend_type is None:
        backend_type = STORAGE_BACKEND

    # Get or create singleton instance
    manager = StorageManager(backend_type)

    # If instance exists but with different backend, switch it
    if manager._initialized and manager.backend_type != backend_type:
        manager.set_backend_type(backend_type)

    return manager


def create_storage_manager(backend_type: str = 'json') -> StorageManager:
    """
    Factory function to create storage manager (deprecated - use get_storage_manager)
    
    This function is kept for backward compatibility but now returns the singleton instance.
    """
    return get_storage_manager(backend_type)
