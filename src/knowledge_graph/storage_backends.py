import json
from abc import ABC, abstractmethod
from pathlib import Path
from typing import Any, Dict, List, Iterator


class StorageBackend(ABC):
    """Abstract base class for storage backends"""

    @abstractmethod
    def save_structure(self, data: Dict[str, Any], file_path: Path) -> None:
        """Save the code structure to file"""
        pass

    @abstractmethod
    def load_structure(self, file_path: Path) -> Dict[str, Any]:
        """Load the code structure from file"""
        pass

    @abstractmethod
    def save_tags(self, tags: List[Dict[str, Any]], file_path: Path) -> None:
        """Save tags to file"""
        pass

    @abstractmethod
    def load_tags(self, file_path: Path) -> Iterator[Dict[str, Any]]:
        """Load tags from file as iterator"""
        pass

    @abstractmethod
    def get_file_extension(self) -> str:
        """Get the file extension for this storage format"""
        pass


class JSONStorageBackend(StorageBackend):
    """JSON storage backend implementation"""

    def save_structure(self, data: Dict[str, Any], file_path: Path) -> None:
        json_file = file_path.with_suffix('.json')
        with open(json_file, 'w', encoding='utf-8') as f:
            json.dump(data, f, indent=4, ensure_ascii=False)

    def load_structure(self, file_path: Path) -> Dict[str, Any]:
        json_file = file_path.with_suffix('.json')
        with open(json_file, 'r', encoding='utf-8') as f:
            return json.load(f)

    def save_tags(self, tags: List[Dict[str, Any]], file_path: Path) -> None:
        tags_file = file_path.with_suffix('.jsonl')
        if tags_file.exists():
            tags_file.unlink()

        with open(tags_file, 'w', encoding='utf-8') as f:
            for tag in tags:
                json.dump(tag, f, ensure_ascii=False)
                f.write('\n')

    def load_tags(self, file_path: Path) -> Iterator[Dict[str, Any]]:
        tags_file = file_path.with_suffix('.jsonl')
        with open(tags_file, 'r', encoding='utf-8') as f:
            for line in f:
                line = line.strip()
                if line:
                    yield json.loads(line)

    def get_file_extension(self) -> str:
        return '.json'


class MessagePackStorageBackend(StorageBackend):
    """MessagePack storage backend implementation"""

    def __init__(self):
        try:
            import msgpack
            self.msgpack = msgpack
        except ImportError:
            raise ImportError("MessagePack not installed. Install with: pip install msgpack")

    def save_structure(self, data: Dict[str, Any], file_path: Path) -> None:
        msgpack_file = file_path.with_suffix('.msgpack')
        with open(msgpack_file, 'wb') as f:
            packed = self.msgpack.packb(data, use_bin_type=True)
            f.write(packed)

    def load_structure(self, file_path: Path) -> Dict[str, Any]:
        msgpack_file = file_path.with_suffix('.msgpack')
        with open(msgpack_file, 'rb') as f:
            data = self.msgpack.unpackb(f.read(), raw=False)
        return data

    def save_tags(self, tags: List[Dict[str, Any]], file_path: Path) -> None:
        tags_file = file_path.with_suffix('.msgpack')
        with open(tags_file, 'wb') as f:
            self.msgpack.pack(tags, f, use_bin_type=True)

    def load_tags(self, file_path: Path) -> Iterator[Dict[str, Any]]:
        tags_file = file_path.with_suffix('.msgpack')
        with open(tags_file, 'rb') as f:
            tags_data = self.msgpack.unpack(f, raw=False)
            for tag in tags_data:
                yield tag

    def get_file_extension(self) -> str:
        return '.msgpack'
