import time
from typing import Dict, Any, List, Optional

from langchain.callbacks.base import BaseCallbackHandler
from langchain.schema import LLMResult

from .config import MAX_CONTEXT_TOKENS
from .logging_manager import LoggerManager


class TokenTrackingCallback(BaseCallbackHandler):
    """
    Precise token tracking callback for LangChain LLM calls.
    Monitors token usage and triggers compression when approaching limits.
    """

    def __init__(self, max_tokens: int = None):
        """
        Initialize token tracker.
        
        Args:
            max_tokens: Maximum tokens before triggering compression (uses config if None)
        """
        super().__init__()
        self.max_tokens = max_tokens or MAX_CONTEXT_TOKENS

        # Token counters
        self.session_tokens = 0
        self.total_tokens = 0
        self.compression_count = 0

        # Detailed tracking
        self.call_history: List[Dict[str, Any]] = []
        self.compression_needed = False

        # Logger
        self.logger = LoggerManager().logger

    def on_llm_start(self, serialized: Dict[str, Any], prompts: List[str], **kwargs) -> None:
        """Called when LLM starts running."""
        self.logger.debug(f"LLM call started with {len(prompts)} prompts")

    def on_llm_end(self, response: LLMResult, **kwargs) -> None:
        """Called when LLM ends running - extract token usage."""
        try:
            # Extract token usage from different response formats
            token_usage = self._extract_token_usage(response)

            if token_usage:
                prompt_tokens = token_usage.get('prompt_tokens', 0)
                completion_tokens = token_usage.get('completion_tokens', 0)
                total_call_tokens = token_usage.get('total_tokens', 0)

                # Update counters
                self.session_tokens += total_call_tokens
                self.total_tokens += total_call_tokens

                # Record call details
                call_record = {
                    'timestamp': time.time(),
                    'prompt_tokens': prompt_tokens,
                    'completion_tokens': completion_tokens,
                    'total_tokens': total_call_tokens,
                    'session_cumulative': self.session_tokens
                }
                self.call_history.append(call_record)

                # Check if compression is needed
                if self.session_tokens >= self.max_tokens:
                    self.compression_needed = True
                    self.logger.warning(
                        f"Token limit approaching: {self.session_tokens}/{self.max_tokens} tokens. "
                        f"Compression needed."
                    )

                self.logger.debug(
                    f"LLM call completed: {total_call_tokens} tokens "
                    f"(session total: {self.session_tokens})"
                )

        except Exception as e:
            self.logger.error(f"Error tracking tokens in on_llm_end: {e}")

    def on_llm_error(self, error: Exception, **kwargs) -> None:
        """Called when LLM encounters an error."""
        self.logger.error(f"LLM call failed: {error}")

    def _extract_token_usage(self, response: LLMResult) -> Optional[Dict[str, int]]:
        """
        Extract token usage from LLM response.
        Supports multiple response formats from different providers.
        """
        # Try different locations where token usage might be stored

        # Standard LangChain format
        if hasattr(response, 'llm_output') and response.llm_output:
            if 'token_usage' in response.llm_output:
                return response.llm_output['token_usage']

        # Alternative format - check generations
        if hasattr(response, 'generations') and response.generations:
            for generation_list in response.generations:
                for generation in generation_list:
                    if hasattr(generation, 'generation_info') and generation.generation_info:
                        if 'token_usage' in generation.generation_info:
                            return generation.generation_info['token_usage']

        # Fallback - estimate based on content length (rough approximation)
        if hasattr(response, 'generations') and response.generations:
            total_chars = 0
            for generation_list in response.generations:
                for generation in generation_list:
                    if hasattr(generation, 'text'):
                        total_chars += len(generation.text)

            if total_chars > 0:
                # Rough estimate: ~4 characters per token
                estimated_tokens = total_chars // 4
                self.logger.warning(
                    f"No token usage found in response, estimating {estimated_tokens} tokens "
                    f"from {total_chars} characters"
                )
                return {
                    'prompt_tokens': 0,  # Can't estimate input
                    'completion_tokens': estimated_tokens,
                    'total_tokens': estimated_tokens
                }

        self.logger.warning("Could not extract token usage from LLM response")
        return None

    def should_compress(self) -> bool:
        """Check if compression should be triggered."""
        return self.compression_needed

    def reset_session(self) -> Dict[str, int]:
        """
        Reset session counters after compression.
        Returns stats about the reset session.
        """
        stats = {
            'session_tokens_before_reset': self.session_tokens,
            'total_calls': len(self.call_history),
            'compression_count': self.compression_count
        }

        self.session_tokens = 0
        self.compression_needed = False
        self.compression_count += 1

        self.logger.info(
            f"Token session reset after compression #{self.compression_count}. "
            f"Previous session used {stats['session_tokens_before_reset']} tokens "
            f"in {stats['total_calls']} calls."
        )

        return stats

    def get_stats(self) -> Dict[str, Any]:
        """Get comprehensive token usage statistics."""
        recent_calls = self.call_history[-10:] if len(self.call_history) >= 10 else self.call_history

        return {
            'session_tokens': self.session_tokens,
            'total_tokens': self.total_tokens,
            'compression_count': self.compression_count,
            'total_calls': len(self.call_history),
            'compression_needed': self.compression_needed,
            'max_tokens': self.max_tokens,
            'utilization_percent': (self.session_tokens / self.max_tokens) * 100,
            'recent_calls': recent_calls,
            'average_tokens_per_call': (
                self.session_tokens / len(self.call_history)
                if self.call_history else 0
            )
        }

    def log_stats(self) -> None:
        """Log current token usage statistics."""
        stats = self.get_stats()
        self.logger.info(
            f"Token Usage Stats: {stats['session_tokens']}/{stats['max_tokens']} tokens "
            f"({stats['utilization_percent']:.1f}%), "
            f"{stats['total_calls']} calls, "
            f"{stats['compression_count']} compressions"
        )


# Global token tracker instance
_global_token_tracker: Optional[TokenTrackingCallback] = None


def get_global_token_tracker() -> TokenTrackingCallback:
    """Get or create global token tracker instance."""
    global _global_token_tracker
    if _global_token_tracker is None:
        _global_token_tracker = TokenTrackingCallback()
    return _global_token_tracker


def reset_global_token_tracker() -> None:
    """Reset the global token tracker (useful for testing)."""
    global _global_token_tracker
    _global_token_tracker = None
