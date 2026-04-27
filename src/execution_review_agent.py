"""
Execution Review Agent

This agent analyzes test execution results to determine whether test failures
(status_map showing FAILED/ERROR) indicate successful bug reproduction or other
issues that require test improvement.
"""

import json
from typing import Dict, Any

from .common_utils import extract_json_from_content
from .config import get_llm
from .conversation_logger import get_conversation_logger, extract_token_info_from_response
from .logging_manager import LoggerManager
from .prompt_template import EXECUTION_REVIEW_PROMPT_TEMPLATE
from .stream_handler import stream_llm_call
from .tools.common import truncate_output

# 获取全局logger实例
logger = LoggerManager().logger


class ExecutionReviewAgent:
    """
    Agent that reviews test execution results to determine if status_map failures
    (FAILED/ERROR) represent successful bug reproduction or issues requiring test regeneration.
    """

    async def review_execution(
            self,
            status_map: Dict[str, str],
            stdout: str,
            stderr: str,
            issue_description: str,
            root_cause: str,
            hints: str,
            suspicious_locations: str,
            test_case: str,
            dir_name: str,
    ) -> Dict[str, Any]:
        """
        Review test execution results to determine next steps.

        Args:
            status_map: Dict mapping test names to status ("PASSED", "FAILED", "ERROR", "SKIPPED")
            stdout: Test execution stdout
            stderr: Test execution stderr
            issue_description: Original problem statement
            root_cause: Root cause analysis result
            hints: Test generation hints
            suspicious_locations: Suspicious code locations
            test_case: Test Case
            dir_name: Absolute path to the project directory

        Returns:
            Dict containing:
            - issue_reproduced_successfully: bool
            - confidence_score: float (0.0-1.0)
            - reasoning: str
            - recommended_action: str
        """
        logger.info("Starting execution review analysis")

        # Initialize conversation logging
        conv_logger = get_conversation_logger()
        conversation_id = None
        if conv_logger:
            conversation_id = conv_logger.start_conversation("execution_review_agent")
            logger.info(
                f"Starting execution review - status_map: {status_map}, stdout_len: {len(stdout)}, stderr_len: {len(stderr)}"
            )

        # Analyze status_map to determine test outcome
        # If status_map is empty or all PASSED/SKIPPED -> no LLM needed
        result = None
        try:
            if not status_map or all(v in ("PASSED", "SKIPPED") for v in status_map.values()):
                result = self._handle_passed_tests(status_map, stdout, stderr)

                # Log result
                if conv_logger and conversation_id:
                    logger.info(f"Non-LLM analysis result: {json.dumps(result, indent=2)}")

                return result

            # If status_map has FAILED or ERROR, use LLM to analyze if failure indicates bug reproduction
            return await self._analyze_test_failure(
                stdout, stderr, issue_description, root_cause, hints, suspicious_locations, test_case, dir_name,
                conv_logger, conversation_id, status_map
            )
        finally:
            # Ensure conversation is saved even if an error occurs
            if conv_logger and conversation_id:
                try:
                    conv_logger.save_conversation("execution_review_agent", conversation_id)
                except Exception as save_error:
                    logger.error(f"Failed to save conversation: {save_error}")

    @staticmethod
    def _handle_passed_tests(status_map: Dict[str, str], stdout: str, stderr: str) -> Dict[str, Any]:
        """Handle cases where all tests passed or status_map is empty (system error)."""
        # Truncate stdout/stderr to avoid excessively long messages (max 5000 chars)
        truncated_stdout, truncated_stderr, _ = truncate_output(stdout, stderr, max_chars=3000)

        if not status_map:
            # Empty status_map means system error (no tests could run)
            reasoning = (
                f"Hmm, the test didn't even run properly. "
                f"Most likely causes: syntax errors, import problems, or something unexpected happening at runtime. "
                f"Double-check your test code and try again.\n\n"
                f"Execution output:\n--- STDOUT ---\n{truncated_stdout}\n\n--- STDERR ---\n{truncated_stderr}"
            )
            return {
                "issue_reproduced_successfully": False,
                "confidence_score": 1.0,
                "reasoning": reasoning,
                "recommended_action": "regenerate_test"
            }
        else:
            # All tests passed or skipped - bug is not reproduced
            reasoning = (
                f"Hey, so here's the thing — your test passed, but that's actually a problem. "
                f"The bug we're trying to reproduce is still in the codebase, which means the test isn't triggering it at all. "
                f"What we need is a test that FAILS specifically because of the target issue — "
                f"exercise the exact conditions and code path described in the issue, suspicious locations and root cause analysis.\n\n"
                f"Execution output:\n--- STDOUT ---\n{truncated_stdout}\n\n--- STDERR ---\n{truncated_stderr}"
            )
            return {
                "issue_reproduced_successfully": False,
                "confidence_score": 1.0,
                "reasoning": reasoning,
                "recommended_action": "regenerate_test"
            }

    @staticmethod
    async def _analyze_test_failure(stdout: str,
                                    stderr: str,
                                    issue_description: str,
                                    root_cause: str,
                                    hints: str,
                                    suspicious_locations: str,
                                    test_case: str,
                                    dir_name: str,
                                    conv_logger=None,
                                    conversation_id=None,
                                    status_map: Dict[str, str] = None) -> Dict[str, Any]:
        """Use LLM to analyze test failure and determine if it represents successful bug reproduction."""
        if status_map is None:
            status_map = {}
        prompt_information = {
            "dir_name": dir_name,
            "issue_description": issue_description,
            "suspicious_locations": suspicious_locations,
            "test_case": test_case,
            "root_cause": json.dumps(root_cause, indent=2, ensure_ascii=False) if isinstance(root_cause, dict) else str(
                root_cause),
            "stdout": stdout,
            "stderr": stderr,
        }

        prompt = EXECUTION_REVIEW_PROMPT_TEMPLATE.invoke(prompt_information)
        prompt_messages = prompt.to_messages()

        # Log initial prompt (system + user messages)
        if conv_logger and conversation_id:
            conv_logger.log_messages_batch(
                "execution_review_agent",
                prompt_messages,
                conversation_id,
                metadata={"stage": "llm_prompt", "context": "execution_analysis"}
            )

        try:
            # Invoke LLM for analysis
            llm_with_tools = get_llm()
            response = await stream_llm_call(
                llm_with_tools,
                prompt,
                task_name="Execution Review Analysis"
            )
            # Handle case where response.content is None
            if response.content is None:
                result_text = ""
            else:
                result_text = response.content.strip()

            # Log LLM response
            if conv_logger and conversation_id:
                token_info = extract_token_info_from_response(response)
                conv_logger.log_message(
                    "execution_review_agent",
                    response,
                    conversation_id,
                    metadata={"stage": "llm_response", "content_length": len(result_text)},
                    token_info=token_info
                )

            result = extract_json_from_content(result_text)

            # Handle case where JSON parsing failed and returned None
            if result is None:
                fallback_reasoning = (
                    f"Failed to parse LLM response as JSON. Raw response was:\n"
                    f"{result_text[:1000] if result_text else '(empty)'}\n\n"
                    f"Execution output:\n--- STDOUT ---\n{truncate_output(stdout, stderr, max_chars=3000)[0]}\n\n--- STDERR ---\n{truncate_output(stdout, stderr, max_chars=3000)[1]}\n\n"
                    f"Defaulting to test regeneration for safety."
                )
                return {
                    "issue_reproduced_successfully": False,
                    "confidence_score": 0.0,
                    "reasoning": fallback_reasoning,
                    "recommended_action": "regenerate_test"
                }

            # Append truncated execution output to reasoning so feedback is self-contained
            truncated_stdout, truncated_stderr, _ = truncate_output(stdout, stderr, max_chars=3000)
            result["reasoning"] = (
                f"Here's the reviewer's take — read this alongside the execution output below:\n"
                f"{(result.get('reasoning') or '').strip() or 'No reasoning provided.'}\n\n"
                f"Execution output:\n--- STDOUT ---\n{truncated_stdout}\n\n--- STDERR ---\n{truncated_stderr}\n\n"
                f"Suggestion:\n{(result.get('suggestion') or '').strip() or 'No suggestion provided.'}"
            )

            # Log final result
            issue_reproduced = result.get('issue_reproduced_successfully', False)
            confidence_score = result.get('confidence_score', 0.0)
            logger.info(
                f"Analysis complete: reproduced={issue_reproduced}, confidence={confidence_score}")

            logger.info(
                f"Execution review completed: reproduced={issue_reproduced}, confidence={confidence_score}")
            return result

        except Exception as e:
            logger.error(f"Error during execution review analysis: {e}")
            # Conservative fallback - assume test needs regeneration
            fallback_result = {
                "issue_reproduced_successfully": False,
                "confidence_score": 0.0,
                "reasoning": f"Ran into an unexpected error during analysis: {str(e)}. Defaulting to test regeneration for safety.\n\nPlease review the test, issue description, and execution output to figure out what happened.",
                "recommended_action": "regenerate_test"
            }

            # Log error and fallback result
            logger.error(
                f"Error occurred: {str(e)}. Fallback result: {json.dumps(fallback_result, indent=2)}"
            )

            return fallback_result
        finally:
            # Ensure conversation is saved even if an error occurs
            if conv_logger and conversation_id:
                try:
                    conv_logger.save_conversation("execution_review_agent", conversation_id)
                except Exception as save_error:
                    logger.error(f"Failed to save conversation: {save_error}")
