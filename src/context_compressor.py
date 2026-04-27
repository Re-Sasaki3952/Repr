from typing import List, Union, Dict, Any

from langchain_core.messages import BaseMessage, HumanMessage, AIMessage, SystemMessage

from .config import llm
from .logging_manager import LoggerManager
from .prompt_template import CONTEXT_COMPRESSOR_PROMPT_TEMPLATE
from .stream_handler import stream_llm_call
from .token_tracker import get_global_token_tracker

logger = LoggerManager().logger


def messages_to_string(messages: List[Union[dict, BaseMessage]]) -> str:
    """
    Convert messages list to string format for compression.
    """
    conversation_parts = []

    for msg in messages:
        if isinstance(msg, dict):
            # Handle dict format
            role = msg.get('role', 'unknown')
            content = msg.get('content', '')
        elif isinstance(msg, BaseMessage):
            # Handle LangChain BaseMessage format
            if isinstance(msg, SystemMessage):
                role = 'system'
            elif isinstance(msg, HumanMessage):
                role = 'human'
            elif isinstance(msg, AIMessage):
                role = 'assistant'
            else:
                role = 'unknown'
            content = msg.content
        else:
            # Handle other formats
            role = 'unknown'
            content = str(msg)

        if content and content.strip():
            conversation_parts.append(f"**{role.upper()}**: {content.strip()}")

    return "\n\n".join(conversation_parts)


def string_to_messages(compressed_content: str) -> List[BaseMessage]:
    """
    Convert compressed string back to messages format.
    Create a structured conversation from compressed content.
    """
    messages = []

    # Add system message to maintain context
    messages.append(SystemMessage(content=(
        "This is a compressed summary of previous conversation history. "
        "The debugging session is continuing from this point."
    )))

    # Add the compressed content as human message to maintain context
    messages.append(HumanMessage(content=compressed_content))

    # Add acknowledgment from assistant
    messages.append(AIMessage(content=(
        "I understand the compressed context. I'm ready to continue the debugging process "
        "based on the problem summary, root cause analysis, and current status provided."
    )))

    return messages


async def context_compressor(state: Dict[str, Any]) -> Dict[str, Any]:
    """
    Compress conversation history when token limit is approaching.
    
    Args:
        state: Current state containing messages and other context
        
    Returns:
        Updated state with compressed messages
    """
    logger.info("Starting context compression")

    try:
        # Get token tracker and current messages
        token_tracker = get_global_token_tracker()
        current_messages = state.get("messages", [])

        if not current_messages:
            logger.warning("No messages to compress")
            return state

        # Convert messages to string format
        conversation_history = messages_to_string(current_messages)

        logger.info(f"Compressing conversation of {len(conversation_history)} characters "
                    f"from {len(current_messages)} messages")

        # Create compression prompt
        compression_prompt = CONTEXT_COMPRESSOR_PROMPT_TEMPLATE.invoke({
            "conversation_history": conversation_history
        })

        # Call LLM for compression (this will be tracked by token_tracker)
        result = await stream_llm_call(
            llm,
            compression_prompt.to_messages(),
            # extra_body={"top_k": 1, "extend_fields": {"top_k": 1}},
            # For GLM-4.6 and DeepSeek-V3.1
            # extra_body={"top_k": 40, "extend_fields": {"top_k": 40}},
            # For Qwen3-Coder
            # extra_body={"top_k": 20, "extend_fields": {"top_k": 20, "repetition_penalty": 1.05}},
            # DeepSeek-V3.1 does not need any extra body
            task_name="Context Compression"
        )
        compressed_content = result.content

        # Convert compressed content back to messages
        compressed_messages = string_to_messages(compressed_content)

        # Reset token tracker session after successful compression
        reset_stats = token_tracker.reset_session()

        # Preserve important state fields that shouldn't be lost
        preserved_fields = [
            'issue_description', 'root_cause', 'suggestions',
            'dir_name', 'env_server', 'test_cases', 'find_bug'
        ]

        updated_state = {"messages": compressed_messages}

        # Preserve other important state fields
        for field in preserved_fields:
            if field in state:
                updated_state[field] = state[field]

        # Add compression metadata
        updated_state.update({
            "compression_applied": True,
            "compression_count": reset_stats["compression_count"],
            "original_message_count": len(current_messages),
            "compressed_message_count": len(compressed_messages),
            "tokens_before_compression": reset_stats["session_tokens_before_reset"]
        })

        logger.info(
            f"Context compression completed successfully. "
            f"Reduced from {len(current_messages)} to {len(compressed_messages)} messages. "
            f"Previous session used {reset_stats['session_tokens_before_reset']} tokens."
        )

        return updated_state

    except Exception as e:
        logger.error(f"Context compression failed: {e}")
        # Return original state if compression fails
        return state


def compression_checker(state: Dict[str, Any]) -> str:
    """
    Check if compression is needed based on token usage.
    
    Args:
        state: Current state
        
    Returns:
        "compress" if compression needed, "continue" otherwise
    """
    token_tracker = get_global_token_tracker()

    if token_tracker.should_compress():
        logger.info(
            f"Compression triggered: {token_tracker.session_tokens}/{token_tracker.max_tokens} tokens"
        )
        token_tracker.log_stats()
        return "compress"
    else:
        return "continue"


def should_compress_before_state(state: Dict[str, Any], next_state: str) -> bool:
    """
    Check if compression should be performed before entering a specific state.
    
    Args:
        state: Current state
        next_state: Name of the next state
        
    Returns:
        True if compression should be performed
    """
    token_tracker = get_global_token_tracker()

    # States that typically consume many tokens
    high_token_states = {
        'suggestion_generator', 'test_method_generator',
        'feedback_iteration', 'execution_review'
    }

    # More aggressive threshold for high-token states
    threshold = token_tracker.max_tokens * 0.8 if next_state in high_token_states else token_tracker.max_tokens

    needs_compression = token_tracker.session_tokens >= threshold

    if needs_compression:
        logger.info(
            f"Pre-state compression recommended before '{next_state}': "
            f"{token_tracker.session_tokens}/{threshold:.0f} tokens"
        )

    return needs_compression


def estimate_compression_savings(messages: List[Union[dict, BaseMessage]]) -> Dict[str, int]:
    """
    Estimate token savings from compression without actually compressing.
    
    Args:
        messages: Current messages to analyze
        
    Returns:
        Dictionary with estimated savings statistics
    """
    if not messages:
        return {"original_chars": 0, "estimated_savings": 0, "estimated_final": 0}

    conversation_text = messages_to_string(messages)
    original_chars = len(conversation_text)

    # Estimate 60% reduction (40% target size)
    estimated_final_chars = int(original_chars * 0.4)
    estimated_savings = original_chars - estimated_final_chars

    # Rough token estimate (4 chars per token average)
    estimated_token_savings = estimated_savings // 4

    return {
        "original_chars": original_chars,
        "estimated_final_chars": estimated_final_chars,
        "estimated_savings_chars": estimated_savings,
        "estimated_token_savings": estimated_token_savings,
        "estimated_compression_ratio": 0.4
    }
