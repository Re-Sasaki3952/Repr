"""
Error Recovery and Resilience Module

This module provides enhanced error recovery mechanisms for the agent workflow,
including retry strategies, fallback mechanisms, and recovery workflows.
"""

import logging
import time
from functools import wraps
from typing import Dict, Any, Callable, List

from langchain_core.messages import HumanMessage

logger = logging.getLogger(__name__)


class ErrorRecoveryManager:
    """Manages error recovery strategies and fallback mechanisms."""

    def __init__(self):
        self.recovery_strategies = {}
        self.error_count = {}

    def register_recovery_strategy(self, error_type: str, strategy: Callable):
        """Register a recovery strategy for a specific error type."""
        self.recovery_strategies[error_type] = strategy

    def should_retry(self, error_type: str, attempt: int, max_attempts: int = 3) -> bool:
        """Determine if an operation should be retried."""
        return attempt < max_attempts

    def get_backoff_delay(self, attempt: int, base_delay: float = 1.0) -> float:
        """Calculate exponential backoff delay."""
        return base_delay * (2 ** attempt)


def with_retry(max_attempts: int = 3, backoff_delay: float = 1.0,
               retry_on: tuple = (Exception,)):
    """Decorator to add retry functionality to functions."""

    def decorator(func):
        @wraps(func)
        def wrapper(*args, **kwargs):
            last_exception = None

            for attempt in range(max_attempts):
                try:
                    return func(*args, **kwargs)
                except retry_on as e:
                    last_exception = e
                    if attempt < max_attempts - 1:
                        delay = backoff_delay * (2 ** attempt)
                        logger.warning(f"Attempt {attempt + 1} failed for {func.__name__}: {e}. "
                                       f"Retrying in {delay} seconds...")
                        time.sleep(delay)
                    else:
                        logger.error(f"All {max_attempts} attempts failed for {func.__name__}")

            raise last_exception

        return wrapper

    return decorator


def create_error_recovery_prompt(error_type: str, error_details: str,
                                 context: Dict[str, Any]) -> HumanMessage:
    """Create a recovery prompt based on error type and context."""

    recovery_prompts = {
        "tool_execution_error": f"""
A tool execution error occurred: {error_details}

Please try one of the following recovery strategies:
1. Use alternative tools that might provide similar functionality
2. Simplify the query or parameters
3. Break down the complex operation into smaller steps
4. Consider if the information is available through different means

Context: {context.get('operation', 'Unknown operation')}
""",

        "llm_parsing_error": f"""
The LLM response could not be parsed correctly: {error_details}

Please provide your response in the correct format. Make sure to:
1. Use proper JSON formatting if JSON is expected
2. Include all required fields
3. Follow the specified output format exactly
4. Avoid extra text outside the expected format

Context: {context.get('expected_format', 'Unknown format expected')}
""",

        "graph_query_error": f"""
Failed to query the Code Knowledge Graph: {error_details}

Please try:
1. Using more general search terms
2. Breaking down complex queries into simpler ones
3. Using alternative search approaches
4. Consider if the information might not be available in the current codebase

Context: {context.get('query_type', 'Unknown query type')}
""",

        "test_execution_error": f"""
Test execution failed: {error_details}

Recovery strategies:
1. Check for missing imports or dependencies
2. Verify the test setup and environment
3. Simplify the test case to isolate the issue
4. Consider if the test approach needs to be changed

Context: {context.get('test_type', 'Unknown test type')}
"""
    }

    prompt_text = recovery_prompts.get(error_type, f"""
An error occurred: {error_details}

Please review the error and try an alternative approach.
Context: {context}
""")

    return HumanMessage(prompt_text)


def validate_state_integrity(state: Dict[str, Any], required_fields: List[str]) -> bool:
    """Validate that the state contains all required fields."""
    missing_fields = [field for field in required_fields if field not in state or state[field] is None]

    if missing_fields:
        logger.error(f"State validation failed. Missing fields: {missing_fields}")
        return False

    return True


def create_state_recovery_strategy(missing_fields: List[str]) -> Dict[str, Any]:
    """Create a recovery strategy for missing state fields."""
    recovery_state = {}

    field_defaults = {
        "messages": [],
        "feedback_times": 0,
        "max_feedback_times": 3,
        "find_bug": False,
        "test_case": None,
        "test_result": "Unknown",
        "test_report": "",
        "execute_result": False,
        "compile_result": False
    }

    for field in missing_fields:
        if field in field_defaults:
            recovery_state[field] = field_defaults[field]
            logger.info(f"Applied default value for missing field: {field}")
        else:
            logger.warning(f"No default value available for missing field: {field}")

    return recovery_state


class CircuitBreaker:
    """Circuit breaker pattern implementation for failing operations."""

    def __init__(self, failure_threshold: int = 5, recovery_timeout: int = 60):
        self.failure_threshold = failure_threshold
        self.recovery_timeout = recovery_timeout
        self.failure_count = 0
        self.last_failure_time = None
        self.state = "CLOSED"  # CLOSED, OPEN, HALF_OPEN

    def call(self, func: Callable, *args, **kwargs):
        """Execute function with circuit breaker protection."""
        if self.state == "OPEN":
            if time.time() - self.last_failure_time < self.recovery_timeout:
                raise Exception("Circuit breaker is OPEN")
            else:
                self.state = "HALF_OPEN"

        try:
            result = func(*args, **kwargs)
            self.on_success()
            return result
        except Exception as e:
            self.on_failure()
            raise e

    async def acall(self, func: Callable, *args, **kwargs):
        """Execute async function with circuit breaker protection."""
        if self.state == "OPEN":
            if time.time() - self.last_failure_time < self.recovery_timeout:
                raise Exception("Circuit breaker is OPEN")
            else:
                self.state = "HALF_OPEN"

        try:
            result = await func(*args, **kwargs)
            self.on_success()
            return result
        except Exception as e:
            self.on_failure()
            raise e

    def on_success(self):
        """Handle successful operation."""
        self.failure_count = 0
        self.state = "CLOSED"

    def on_failure(self):
        """Handle failed operation."""
        self.failure_count += 1
        self.last_failure_time = time.time()

        if self.failure_count >= self.failure_threshold:
            self.state = "OPEN"
            logger.warning(f"Circuit breaker opened after {self.failure_count} failures")


# Global circuit breaker instances
tool_circuit_breaker = CircuitBreaker(failure_threshold=3, recovery_timeout=30)
llm_circuit_breaker = CircuitBreaker(failure_threshold=5, recovery_timeout=60)
ckg_circuit_breaker = CircuitBreaker(failure_threshold=3, recovery_timeout=45)
