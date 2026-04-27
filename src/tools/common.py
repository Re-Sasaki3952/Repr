import os
from os import PathLike
from typing import Dict, Any

from ..docker_container_manager import ContainerInfo
from ..logging_manager import LoggerManager

logger = LoggerManager().logger
_dir_name: str | PathLike = os.getcwd()
_container_info: ContainerInfo | None = None


def set_dir_name(dir_name: str | PathLike):
    global _dir_name
    _dir_name = dir_name


def set_container_info(container_info):
    """Set container information for tools to use Docker execution"""
    global _container_info
    _container_info = container_info


def get_container_info():
    """Get current container information"""
    return _container_info


def get_dir_name() -> str:
    return _dir_name


def truncate_output(stdout: str, stderr: str, max_chars: int = 5000) -> tuple[str, str, bool]:
    """
    Truncate stdout and stderr if they exceed the character limit, preserving head and tail.
    Priority: stderr (errors) get reserved space, stdout gets remaining space.
    Each stream preserves its beginning and ending content when truncated.

    Args:
        stdout: Standard output string
        stderr: Standard error string
        max_chars: Maximum total characters allowed (default: 4000)

    Returns:
        tuple: (truncated_stdout, truncated_stderr, was_truncated)
    """
    if len(stdout) + len(stderr) <= max_chars:
        return stdout, stderr, False

    # Reserve space for stderr (errors are more important)
    # Allocate up to 25% of max_chars for stderr, but no more than actual stderr length
    stderr_reserved = min(len(stderr), max_chars // 4)
    stdout_limit = max_chars - stderr_reserved

    # Ensure stdout_limit is not negative
    stdout_limit = max(0, stdout_limit)

    truncated = False

    # Truncate stdout if needed (head-tail preservation)
    if len(stdout) > stdout_limit:
        stdout = _truncate_head_tail(stdout, stdout_limit, "STDOUT")
        truncated = True

    # Truncate stderr if needed (head-tail preservation)
    if len(stderr) > stderr_reserved:
        stderr = _truncate_head_tail(stderr, stderr_reserved, "STDERR")
        truncated = True

    return stdout, stderr, truncated


def _truncate_head_tail(text: str, limit: int, label: str) -> str:
    """
    Truncate text to fit within limit, preserving head (beginning) and tail (ending).

    The truncation message format: head + "\n... [" + label + " TRUNCATED: N chars omitted]"

    Args:
        text: The text to truncate
        limit: Maximum characters allowed for the result
        label: Label for truncation message (e.g., "STDOUT", "STDERR")

    Returns:
        Truncated text with head and tail preserved
    """
    if limit <= 0:
        return f"[{label} TRUNCATED: {len(text)} chars omitted - no space available]"

    # Calculate exact truncation message length first
    omitted = len(text) - limit
    msg_prefix = f"\n... [{label} TRUNCATED: "
    msg_suffix = " chars omitted]"
    msg_body = msg_prefix + str(omitted) + msg_suffix
    msg_len = len(msg_body) + 1  # +1 for the \n before tail

    # Ensure we have enough space for at least head + tail + message
    min_head_size = 10
    min_tail_size = 5

    if limit <= min_head_size + min_tail_size + msg_len:
        # Not enough space for meaningful head-tail, just truncate prefix
        return text[:limit] + f"\n... [{label} TRUNCATED: {omitted} chars omitted]"

    # Allocate space: head and tail split remaining space
    available_for_content = limit - msg_len
    head_size = max(min_head_size, available_for_content // 2)
    tail_size = available_for_content - head_size

    # Ensure tail is at least some minimum
    if tail_size < min_tail_size:
        # Re-balance
        tail_size = min_tail_size
        head_size = available_for_content - tail_size

    if head_size <= 0 or tail_size <= 0:
        return text[:limit] + f"\n... [{label} TRUNCATED: {omitted} chars omitted]"

    head = text[:head_size]
    tail = text[-tail_size:] if tail_size > 0 else ""

    return head + msg_body + "\n" + tail if tail else head + msg_body


def create_tool_response(
        success: bool,
        data: Any = None,
        error_msg: str = None,
        output_truncated: bool = False,
        **metadata
) -> Dict[str, Any]:
    """
    Create a standardized tool response with consistent format across all tools.

    Args:
        success (bool): Whether the operation was successful
        data (Any): Tool-specific response data (None for failures)
        error_msg (str, optional): Error description if failed
        output_truncated (bool): Whether output was truncated due to size limits
        **metadata: Additional tool-specific metadata

    Returns:
        Dict[str, Any]: Standardized response dictionary with format:
            - status: "success" or "failure"
            - data: Tool response data
            - error_message: Error description (None if successful)
            - output_truncated: Boolean indicating truncation
            - Any additional metadata passed via **metadata
    """
    response = {
        "status": "success" if success else "failure",
        "data": data,
        "error_message": error_msg,
        "output_truncated": output_truncated
    }

    # Add any additional metadata
    response.update(metadata)

    return response
