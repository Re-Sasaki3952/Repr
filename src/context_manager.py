"""
Context Management Module

This module handles context preservation and flow between different agents
in the workflow, ensuring that important information is not lost during
state transitions and agent handoffs.
"""

import logging
from datetime import datetime
from typing import Dict, Any, List, Optional

logger = logging.getLogger(__name__)


class ContextManager:
    """Manages context preservation across agent workflow."""

    def __init__(self):
        self.context_history = []
        self.critical_context_keys = {
            # Core problem context
            "issue_description",
            "root_cause",
            "instance_id",
            "dir_name",

            # Test generation context
            "hints",
            "test_case",
            "test_class_name",

            # Raw execution context (new format only)
            "raw_test_output",
            "execution_review_result",
            "issue_reproduced_successfully",

            # Environment context
            "env_server",

            # Workflow context
            "messages",
            "feedback_times",
            "max_feedback_times"
        }

    def preserve_context(self, current_state: Dict[str, Any],
                         transition_name: str) -> Dict[str, Any]:
        """Preserve critical context during state transitions."""
        logger.info(f"Preserving context for transition: {transition_name}")

        # Extract critical context
        preserved_context = {}
        missing_keys = []

        for key in self.critical_context_keys:
            if key in current_state:
                preserved_context[key] = current_state[key]
            else:
                missing_keys.append(key)

        if missing_keys:
            logger.warning(f"Missing context keys in {transition_name}: {missing_keys}")

        # Record context snapshot
        context_snapshot = {
            "timestamp": datetime.now().isoformat(),
            "transition": transition_name,
            "preserved_keys": list(preserved_context.keys()),
            "missing_keys": missing_keys,
            "state_size": len(current_state)
        }
        self.context_history.append(context_snapshot)

        return preserved_context

    def merge_context(self, base_context: Dict[str, Any],
                      new_context: Dict[str, Any],
                      priority: str = "new") -> Dict[str, Any]:
        """Merge two context dictionaries with conflict resolution."""
        merged = base_context.copy()

        for key, value in new_context.items():
            if key in merged:
                if priority == "new":
                    logger.debug(f"Context key '{key}' updated: {type(merged[key])} -> {type(value)}")
                    merged[key] = value
                elif priority == "preserve":
                    logger.debug(f"Context key '{key}' preserved: keeping existing value")
                    # Keep existing value
                    pass
                else:  # smart merge
                    merged[key] = self._smart_merge_values(merged[key], value, key)
            else:
                merged[key] = value

        return merged

    def _smart_merge_values(self, existing: Any, new: Any, key: str) -> Any:
        """Smart merge strategy for conflicting values."""
        # For lists, append new items
        if isinstance(existing, list) and isinstance(new, list):
            return existing + new

        # For dictionaries, merge recursively  
        if isinstance(existing, dict) and isinstance(new, dict):
            result = existing.copy()
            result.update(new)
            return result

        # For messages, prefer newer messages but preserve history
        if key == "messages":
            if isinstance(existing, list) and isinstance(new, list):
                return existing + new

        # For counters, take the maximum
        if key in ["feedback_times", "root_cause_analysis_count"]:
            if isinstance(existing, int) and isinstance(new, int):
                return max(existing, new)

        # Default: prefer new value
        logger.debug(f"Smart merge for '{key}': using new value ({type(new)})")
        return new

    def validate_context_integrity(self, context: Dict[str, Any],
                                   required_keys: Optional[List[str]] = None) -> tuple[bool, List[str]]:
        """Validate context has all required keys and values."""
        if required_keys is None:
            required_keys = list(self.critical_context_keys)

        missing_keys = []
        invalid_keys = []

        for key in required_keys:
            if key not in context:
                missing_keys.append(key)
            elif context[key] is None:
                invalid_keys.append(key)

        is_valid = len(missing_keys) == 0 and len(invalid_keys) == 0

        if not is_valid:
            logger.warning(f"Context validation failed. Missing: {missing_keys}, Invalid: {invalid_keys}")

        return is_valid, missing_keys + invalid_keys

    def get_context_summary(self, context: Dict[str, Any]) -> Dict[str, Any]:
        """Get a summary of current context for debugging."""
        raw_output = context.get("raw_test_output", {})
        review_result = context.get("execution_review_result", {})

        summary = {
            "total_keys": len(context),
            "critical_keys_present": len([k for k in self.critical_context_keys if k in context]),
            "critical_keys_missing": [k for k in self.critical_context_keys if k not in context],
            "message_count": len(context.get("messages", [])),
            "has_test_case": context.get("test_case") is not None,
            "has_root_cause": bool(context.get("root_cause")),
            "feedback_times": context.get("feedback_times", 0),
            "issue_reproduced_successfully": context.get("issue_reproduced_successfully", False),
            "raw_execution_exit_code": raw_output.get("exit_code", "Unknown"),
            "execution_review_confidence": review_result.get("confidence_score", "Unknown"),
            "execution_review_reasoning": bool(review_result.get("reasoning"))
        }

        return summary

    def create_context_checkpoint(self, context: Dict[str, Any],
                                  checkpoint_name: str) -> str:
        """Create a checkpoint of current context."""
        checkpoint_id = f"{checkpoint_name}_{datetime.now().strftime('%Y%m%d_%H%M%S')}"

        checkpoint_data = {
            "id": checkpoint_id,
            "name": checkpoint_name,
            "timestamp": datetime.now().isoformat(),
            "context": context.copy(),
            "summary": self.get_context_summary(context)
        }

        logger.info(f"Created context checkpoint: {checkpoint_id}")
        return checkpoint_id

    def get_transition_history(self) -> List[Dict[str, Any]]:
        """Get history of context transitions."""
        return self.context_history.copy()


# Global context manager instance
context_manager = ContextManager()


def ensure_context_flow(from_state: Dict[str, Any],
                        to_state: Dict[str, Any],
                        transition_name: str) -> Dict[str, Any]:
    """Ensure proper context flow between states."""
    logger.info(f"Ensuring context flow: {transition_name}")

    # Preserve critical context from source state
    preserved_context = context_manager.preserve_context(from_state, transition_name)

    # Merge with destination state
    merged_context = context_manager.merge_context(
        preserved_context,
        to_state,
        priority="smart"
    )

    # Validate the merged context
    is_valid, issues = context_manager.validate_context_integrity(merged_context)

    if not is_valid:
        logger.warning(f"Context integrity issues after {transition_name}: {issues}")

    return merged_context


def create_state_bridge(source_agent: str, target_agent: str,
                        shared_context: Dict[str, Any]) -> Dict[str, Any]:
    """Create a bridge between different agent states."""
    logger.info(f"Creating state bridge: {source_agent} -> {target_agent}")

    # Agent-specific context mapping
    bridge_mapping = {
        ("planner", "generator"): {
            "preserve": ["issue_description", "root_cause", "hints", "dir_name", "env_server"],
            "initialize": {"feedback_times": 0, "max_feedback_times": 3, "issue_reproduced_successfully": False}
        },
        ("generator", "planner"): {
            "preserve": ["test_case", "raw_test_output", "execution_review_result", "issue_reproduced_successfully"],
            "initialize": {}
        }
    }

    bridge_key = (source_agent.lower(), target_agent.lower())
    bridge_config = bridge_mapping.get(bridge_key, {
        "preserve": list(context_manager.critical_context_keys),
        "initialize": {}
    })

    # Create bridge context
    bridge_context = {}

    # Preserve specified keys
    for key in bridge_config.get("preserve", []):
        if key in shared_context:
            bridge_context[key] = shared_context[key]

    # Initialize new keys
    bridge_context.update(bridge_config.get("initialize", {}))

    logger.info(f"Bridge created with {len(bridge_context)} context keys")
    return bridge_context
