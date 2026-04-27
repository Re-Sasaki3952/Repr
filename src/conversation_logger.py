import json
import threading
from datetime import datetime
from pathlib import Path
from typing import Dict, List, Any, Optional, Union
from uuid import uuid4

from langchain_core.messages import BaseMessage, HumanMessage, AIMessage, ToolMessage, SystemMessage

from .logging_manager import LoggerManager


class PathAwareJSONEncoder(json.JSONEncoder):
    """Custom JSON encoder that handles PosixPath objects."""

    def default(self, obj):
        if isinstance(obj, Path):
            return str(obj)
        return super().default(obj)


logger = LoggerManager().logger


class ConversationLogger:
    """
    Centralized conversation logger for capturing complete LLM interactions across all agents.
    
    Features:
    - Thread-safe logging with file locking
    - Separate JSON files for different agents  
    - Complete message history including system, user, assistant, and tool messages
    - Standardized message format with timestamps and metadata
    - Non-intrusive integration with existing agent code
    """

    def __init__(self, instance_id: str, base_output_dir: str = "outputs"):
        """
        Initialize conversation logger for a specific instance.
        
        Args:
            instance_id: SWE-Bench instance ID for organizing conversations
            base_output_dir: Base directory for output files
        """
        self.instance_id = instance_id
        self.base_output_dir = base_output_dir
        self.conversations_dir = Path(base_output_dir) / instance_id / "conversations"

        # Create conversations directory
        self.conversations_dir.mkdir(parents=True, exist_ok=True)

        # Thread lock for file operations
        self._lock = threading.Lock()

        # In-memory conversation cache to avoid frequent file I/O
        self._conversation_cache: Dict[str, List[Dict]] = {}

        logger.info(f"ConversationLogger initialized for instance {instance_id}")

    def start_conversation(self, agent_name: str, conversation_id: Optional[str] = None) -> str:
        """
        Start a new conversation for an agent.
        
        Args:
            agent_name: Name of the agent (e.g., 'planner_agent', 'test_generation_agent')
            conversation_id: Optional conversation ID, generated if not provided
            
        Returns:
            str: Conversation ID for tracking this conversation
        """
        if conversation_id is None:
            conversation_id = f"{agent_name}_{uuid4().hex[:8]}"

        cache_key = f"{agent_name}_{conversation_id}"

        with self._lock:
            if cache_key not in self._conversation_cache:
                self._conversation_cache[cache_key] = []
                logger.info(f"Started new conversation {conversation_id} for {agent_name}")

        return conversation_id

    def log_message(self,
                    agent_name: str,
                    message: Union[BaseMessage, Dict, str],
                    conversation_id: str,
                    metadata: Optional[Dict[str, Any]] = None,
                    token_info: Optional[Dict[str, int]] = None) -> None:
        """
        Log a single message to the conversation.

        Args:
            agent_name: Name of the agent
            message: Message to log (LangChain message, dict, or string)
            conversation_id: Conversation ID to append to
            metadata: Optional metadata (e.g., iteration count, tool execution time)
            token_info: Optional token info dict with keys: input_tokens, output_tokens, total_tokens
        """
        cache_key = f"{agent_name}_{conversation_id}"

        # Convert message to standardized format
        standardized_message = self._standardize_message(message, metadata)

        # Add token info if provided
        if token_info:
            standardized_message["token_info"] = {
                "input_tokens": token_info.get("input_tokens", 0),
                "output_tokens": token_info.get("output_tokens", 0),
                "total_tokens": token_info.get("total_tokens", 0)
            }

        with self._lock:
            if cache_key not in self._conversation_cache:
                self._conversation_cache[cache_key] = []

            self._conversation_cache[cache_key].append(standardized_message)

    def log_messages_batch(self,
                           agent_name: str,
                           messages: List[Union[BaseMessage, Dict, str]],
                           conversation_id: str,
                           metadata: Optional[Dict[str, Any]] = None) -> None:
        """
        Log multiple messages in batch for efficiency.
        
        Args:
            agent_name: Name of the agent
            messages: List of messages to log
            conversation_id: Conversation ID to append to
            metadata: Optional metadata applied to all messages
        """
        cache_key = f"{agent_name}_{conversation_id}"

        standardized_messages = [
            self._standardize_message(msg, metadata)
            for msg in messages
        ]

        with self._lock:
            if cache_key not in self._conversation_cache:
                self._conversation_cache[cache_key] = []

            self._conversation_cache[cache_key].extend(standardized_messages)

    @staticmethod
    def _filter_message_for_save(message: Dict[str, Any]) -> Dict[str, Any]:
        """
        Filter message to only include required fields for JSON output.
        Only keeps: role, content, tool_calls, tool_call_id, name, token_usage.
        """
        filtered = {}
        if "role" in message:
            filtered["role"] = message["role"]
        if "content" in message:
            filtered["content"] = message["content"]
        if "tool_calls" in message:
            filtered["tool_calls"] = message["tool_calls"]
        if "tool_call_id" in message:
            filtered["tool_call_id"] = message["tool_call_id"]
        if "name" in message:
            filtered["name"] = message["name"]
        if "token_info" in message:
            filtered["token_usage"] = message["token_info"]
        return filtered

    def _save_conversation_unlocked(self, agent_name: str, conversation_id: str) -> None:
        """
        Save conversation to disk immediately (internal method without locking).

        Args:
            agent_name: Name of the agent
            conversation_id: Conversation ID to save
        """
        cache_key = f"{agent_name}_{conversation_id}"
        file_path = self.conversations_dir / f"{agent_name}_messages.json"

        if cache_key not in self._conversation_cache:
            logger.warning(f"No conversation found for {cache_key}")
            return

        # Filter messages to only include required fields
        filtered_messages = [
            ConversationLogger._filter_message_for_save(msg) for msg in self._conversation_cache[cache_key]
        ]

        conversation_data = {
            "instance_id": self.instance_id,
            "agent_name": agent_name,
            "conversation_id": conversation_id,
            "timestamp": datetime.now().isoformat(),
            "total_messages": len(filtered_messages),
            "messages": filtered_messages
        }

        # Load existing conversations if file exists
        existing_conversations = []
        if file_path.exists():
            try:
                with open(file_path, 'r', encoding='utf-8') as f:
                    content = f.read().strip()
                    if content:
                        existing_data = json.loads(content)
                        if isinstance(existing_data, list):
                            existing_conversations = existing_data
                        else:
                            existing_conversations = [existing_data]
            except (json.JSONDecodeError, Exception) as e:
                logger.error(f"Error reading existing conversation file {file_path}: {e}")
                existing_conversations = []

        # Add new conversation
        existing_conversations.append(conversation_data)

        # Write updated conversations
        try:
            with open(file_path, 'w', encoding='utf-8') as f:
                json.dump(existing_conversations, f, indent=2, ensure_ascii=False, cls=PathAwareJSONEncoder)
            logger.info(f"Saved conversation {conversation_id} for {agent_name} to {file_path}")
        except Exception as e:
            logger.error(f"Error saving conversation to {file_path}: {e}")

    def save_conversation(self, agent_name: str, conversation_id: str) -> None:
        """
        Save conversation to disk immediately.
        
        Args:
            agent_name: Name of the agent
            conversation_id: Conversation ID to save
        """
        with self._lock:
            self._save_conversation_unlocked(agent_name, conversation_id)

    def save_all_conversations(self) -> None:
        """Save all cached conversations to disk."""
        with self._lock:
            for cache_key in list(self._conversation_cache.keys()):
                # Split cache_key to extract agent_name and conversation_id
                # The cache_key format is "{agent_name}_{conversation_id}"
                # We need to find the first underscore after the agent_name
                parts = cache_key.split('_')
                if len(parts) >= 2:
                    # The conversation_id is the last part, and everything before it is the agent_name
                    conversation_id = parts[-1]
                    agent_name = '_'.join(parts[:-1])
                    self._save_conversation_unlocked(agent_name, conversation_id)
                else:
                    # Fallback: if format is unexpected, use the whole cache_key as conversation_id
                    # and try to infer agent_name from cache_key
                    logger.warning(f"Unexpected cache_key format: {cache_key}")
                    self._save_conversation_unlocked(cache_key, cache_key)

            logger.info(f"Saved all {len(self._conversation_cache)} conversations to disk")

    def _convert_paths_to_strings(self, obj: Any) -> Any:
        """
        Recursively convert PosixPath objects to strings in nested data structures.
        
        Args:
            obj: Object that may contain PosixPath instances
            
        Returns:
            Object with PosixPath instances converted to strings
        """
        if isinstance(obj, Path):
            return str(obj)
        elif isinstance(obj, dict):
            return {key: self._convert_paths_to_strings(value) for key, value in obj.items()}
        elif isinstance(obj, list):
            return [self._convert_paths_to_strings(item) for item in obj]
        elif isinstance(obj, tuple):
            return tuple(self._convert_paths_to_strings(item) for item in obj)
        else:
            return obj

    def _standardize_message(self,
                             message: Union[BaseMessage, Dict, str],
                             metadata: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
        """
        Convert various message formats to standardized dictionary format.
        
        Args:
            message: Message in various formats
            metadata: Optional metadata to include
            
        Returns:
            Dict: Standardized message format
        """
        timestamp = datetime.now().isoformat()
        base_msg = {
            "timestamp": timestamp,
            "metadata": self._convert_paths_to_strings(metadata or {})
        }

        if isinstance(message, BaseMessage):
            # LangChain message types
            base_msg.update({
                "role": self._get_role_from_message(message),
                "content": message.content,
            })

            # Handle tool calls for AI messages
            if hasattr(message, 'tool_calls') and message.tool_calls:
                base_msg["tool_calls"] = [
                    {
                        "id": tc.get('id') if isinstance(tc, dict) else getattr(tc, 'id', None),
                        "name": tc.get('name') if isinstance(tc, dict) else getattr(tc, 'name', None),
                        "args": self._convert_paths_to_strings(
                            tc.get('args') if isinstance(tc, dict) else getattr(tc, 'args', {})
                        )
                    }
                    for tc in message.tool_calls
                ]

            # Handle tool call ID for tool messages
            if isinstance(message, ToolMessage):
                base_msg["tool_call_id"] = getattr(message, 'tool_call_id', None)
                base_msg["name"] = getattr(message, 'name', None)

        elif isinstance(message, dict):
            # Dictionary format
            converted_message = self._convert_paths_to_strings(message)
            base_msg.update({
                "role": converted_message.get("role", "unknown"),
                "content": converted_message.get("content", ""),
                "tool_calls": converted_message.get("tool_calls", []),
                "tool_call_id": converted_message.get("tool_call_id", None),
                "name": converted_message.get("name", None)
            })

        elif isinstance(message, str):
            # String format - assume it's content
            base_msg.update({
                "role": "unknown",
                "content": message
            })

        else:
            # Fallback for unknown types
            base_msg.update({
                "role": "unknown",
                "content": str(message)
            })

        return base_msg

    def _get_role_from_message(self, message: BaseMessage) -> str:
        """Get role string from LangChain message type."""
        if isinstance(message, SystemMessage):
            return "system"
        elif isinstance(message, HumanMessage):
            return "user"
        elif isinstance(message, AIMessage):
            return "assistant"
        elif isinstance(message, ToolMessage):
            return "tool"
        else:
            return "unknown"

    def get_conversation_summary(self, agent_name: str, conversation_id: str) -> Dict[str, Any]:
        """
        Get summary statistics for a conversation.
        
        Args:
            agent_name: Name of the agent
            conversation_id: Conversation ID
            
        Returns:
            Dict: Summary statistics
        """
        cache_key = f"{agent_name}_{conversation_id}"

        with self._lock:
            if cache_key not in self._conversation_cache:
                return {"error": "Conversation not found"}

            messages = self._conversation_cache[cache_key]
            role_counts = {}
            tool_call_counts = 0

            for msg in messages:
                role = msg.get("role", "unknown")
                role_counts[role] = role_counts.get(role, 0) + 1

                if msg.get("tool_calls"):
                    tool_call_counts += len(msg["tool_calls"])

            return {
                "total_messages": len(messages),
                "role_distribution": role_counts,
                "tool_calls": tool_call_counts,
                "first_message_time": messages[0]["timestamp"] if messages else None,
                "last_message_time": messages[-1]["timestamp"] if messages else None
            }


# Global conversation logger instance - will be initialized per instance
_conversation_logger: Optional[ConversationLogger] = None


def initialize_conversation_logger(instance_id: str, base_output_dir: str = "outputs") -> ConversationLogger:
    """Initialize global conversation logger for an instance."""
    global _conversation_logger
    _conversation_logger = ConversationLogger(instance_id, base_output_dir)
    return _conversation_logger


def get_conversation_logger() -> Optional[ConversationLogger]:
    """Get the global conversation logger instance."""
    return _conversation_logger


def extract_token_info_from_response(response: AIMessage) -> Optional[Dict[str, int]]:
    """
    Extract token usage info from an AIMessage response.

    Args:
        response: AIMessage response from LLM call

    Returns:
        Dict with input_tokens, output_tokens, total_tokens or None if not available
    """
    if not isinstance(response, AIMessage):
        return None

    # Try to get token info from response_metadata
    metadata = getattr(response, 'response_metadata', {})
    if not metadata:
        return None

    # Check for different providers' token usage formats
    # OpenAI-style
    if 'token_usage' in metadata:
        usage = metadata['token_usage']
        return {
            'input_tokens': usage.get('prompt_tokens', 0),
            'output_tokens': usage.get('completion_tokens', 0),
            'total_tokens': usage.get('total_tokens', 0)
        }

    # Alternative: direct fields in metadata (some providers)
    if 'input_tokens' in metadata:
        return {
            'input_tokens': metadata.get('input_tokens', 0),
            'output_tokens': metadata.get('output_tokens', 0),
            'total_tokens': metadata.get('total_tokens', 0)
        }

    return None


def log_agent_conversation(agent_name: str,
                           messages: Union[List[BaseMessage], BaseMessage],
                           conversation_id: Optional[str] = None,
                           metadata: Optional[Dict[str, Any]] = None,
                           token_info: Optional[Dict[str, int]] = None) -> str:
    """
    Convenience function to log agent conversations.

    Args:
        agent_name: Name of the agent
        messages: Message(s) to log
        conversation_id: Optional conversation ID, will be generated if not provided
        metadata: Optional metadata
        token_info: Optional token info dict with keys: input_tokens, output_tokens, total_tokens

    Returns:
        str: Conversation ID used for logging
    """
    global _conversation_logger

    if _conversation_logger is None:
        logger.warning("ConversationLogger not initialized. Call initialize_conversation_logger() first.")
        return ""

    if conversation_id is None:
        conversation_id = _conversation_logger.start_conversation(agent_name)

    if isinstance(messages, list):
        _conversation_logger.log_messages_batch(agent_name, messages, conversation_id, metadata)
    else:
        _conversation_logger.log_message(agent_name, messages, conversation_id, metadata, token_info)

    return conversation_id
