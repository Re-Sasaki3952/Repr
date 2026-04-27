"""
This script implements a fixed-step repair pipeline for the SWE-bench dataset,
following the process outlined below. It uses a direct OpenAI client for LLM calls
and interacts with a Docker environment for file operations and testing.

Pipeline Steps:
1. Localization: An LLM identifies suspicious files based on the issue and file tree.
2. Repair: A separate LLM conversation proposes a code change (file path, old string, new string)
    based on the content of suspicious files.
3. Patch & Test: The change is applied, and the reproduction test is executed in an
    isolated Docker container.
4. Iteration: If the test fails, the results (stdout, stderr) are fed back to the
    LLM to generate a new patch. This loop runs for a maximum of 3 iterations.
5. Output: The final generated patch and the outcome are saved.

NOTE: This implementation handles truncation of long file contents and test outputs
to stay within the LLM's context limits.
"""

import argparse
import asyncio
import difflib
import json
import logging
import os
import re
from pathlib import Path
from typing import Dict, Any, List, Optional, Tuple, Union, cast

import docker
import httpx
import openai
from tenacity import retry, stop_after_attempt, wait_random_exponential

from ..docker_container_manager import get_docker_manager, ContainerInfo
from ..environment_service import EnvironmentService
from ..swebench.harness.constants import (
    KEY_INSTANCE_ID,
    KEY_MODEL,
    KEY_PREDICTION,
    RUN_EVALUATION_LOG_DIR,
    SWEbenchInstance
)
from ..swebench.harness.run_evaluation import run_instance
from ..swebench.harness.test_spec.test_spec import make_test_spec

# Configure logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# Configure OpenAI client from environment variables
if os.getenv("OPENAI_API_KEY"):
    openai.api_key = os.getenv("OPENAI_API_KEY")
    openai.base_url = os.getenv("OPENAI_API_BASE")
else:
    logger.warning("OPENAI_API_KEY and OPENAI_API_BASE environment variables are not set. Using dummy values.")

# Constants
MAX_ITERATIONS = 5  # 固定5轮迭代，与agent_with_multi_test.py对齐
MAX_FILE_CONTENT_LENGTH = 15000  # Max characters for a single file's content
MAX_TEST_OUTPUT_LENGTH = 5000  # Max characters for stdout/stderr from tests
MAX_LOG_LENGTH = 5000  # Max characters for test logs in feedback messages

# --- Prompt Templates ---

LOCALIZATION_PROMPT_TEMPLATE = """
You are a software engineer tasked with identifying suspicious files that might be related to a given issue.
I will provide you with the project's file structure and the issue description.
Your goal is to return a JSON list which holds a list of absolute file paths.

<issue_description>
{issue_description}
</issue_description>

<file_structure>
{file_structure}
</file_structure>

Please respond with ONLY the JSON list, enclosed in triple backticks (```json ... ```).
For example:
```json
["/testbed/a.py", "/testbed/b.py"]
```
"""

JSON_FORMAT_INSTRUCTIONS_REPAIR = """Please provide your response in a JSON list format. Each element in the list represent a modification to a file. Each modification should be an object with "file_path", "old_str", "new_str" and "expected_replacements". 
The "old_str" should be a block of text from the file to be replaced by "new_str". 
The "expected_replacements" means number of replacements expected and defaults to 1 if not specified. Use when you want to replace multiple occurrences.
Noted that you should NEVER escape `old_str` or `new_str`, that would break the exact literal text requirement.

Example:
```json
[
  {{
    "file_path": "src/original_file.py",
    "old_str": "def some_function():\n    # old line of code\n    return 1",
    "new_str": "def some_function():\n    # new line of code\n    return 2",
    "expected_replacements": 1
  }}
]
```
"""

NO_MODIFICATIONS_RECOVERY_TEMPLATE = """
I was unable to parse a valid JSON list from your last response.
This might be because the format was incorrect, the JSON was malformed, or the key was missing.

Please review the original issue description and the code provided previously. Your task is to provide a valid JSON response containing the necessary code modifications to fix the bug.
Ensure your entire response is a single JSON list enclosed in triple backticks (```json ... ```), with a "modifications" key holding a list of change objects.

{format_instructions}
"""

PATCH_APPLICATION_FAILED_TEMPLATE = """
I tried to apply your last proposed modification, but it failed. The `old_str` you provided was not found in the file `{file_path}`.
This is often due to subtle differences in whitespace, indentation, or escaping.

Based on your `old_str`, I've located the most likely relevant code snippet below, with line numbers from the original file. Please review this snippet carefully and provide a new, corrected modification. Make sure your new `old_str` is an *exact* match of a block of text from this snippet.

<file_snippet>
{file_snippet}
</file_snippet>

{format_instructions}
"""

PATCH_APPLICATION_FAILED_FALLBACK_TEMPLATE = """
I tried to apply your last proposed modification, but it failed. The `old_str` you provided was not found in the file `{file_path}`.
I was unable to find a close match for your `old_str` in the file. This may mean your `old_str` was significantly incorrect.

Here is the full content of the file, which may be truncated if it's too long. Please review it and provide a new, corrected modification.

<full_file_content>
{full_file_content}
</full_file_content>

{format_instructions}
"""

REPAIR_PROMPT_TEMPLATE_INITIAL = """
You are an expert software engineer. Your task is to fix a bug between <issue_description> in the given code repository. Please Do not modify any test files.

Here is the problem statement:
<issue_description>
{problem_statement}
</issue_description>

I have already identified some suspicious files and their contents for you.

<file_contents>
{file_contents}
</file_contents>

Please analyze the problem and the code, and provide minimal and necessary modifications to fix the bug.
{format_instructions}
"""

REPAIR_PROMPT_TEMPLATE_ITERATIVE = """
{feedback_message}

Please analyze the feedback above, re-examine the code, and provide a new set of modifications to fix the bug.
Noted that all the contents you modified are reverted by `git reset --hard HEAD`, so please make complete modifications. Also, the test may be flaky, so if you think your modifications are correct, you can keep it in the output.

{format_instructions}
"""


def _truncate_text(text: str, max_length: int) -> str:
    """Truncates text if it exceeds the maximum length."""
    if len(text) > max_length:
        return text[:max_length] + "\n... (truncated)"
    return text


def _create_feedback_message(last_feedback: Dict[str, Any]) -> str:
    """Generates a concise and structured feedback message for the agent."""

    if not last_feedback:
        return "Your previous attempt failed. Please analyze the issue and submit a patch."

    result = last_feedback.get("result")
    error = last_feedback.get('error', 'N/A')

    if result == "PATCH_APPLY_FAILED":
        return f"Patch application failed. Error: {error}\n\nPlease generate a valid patch."

    if result in ("EXECUTION_FAILED", "ERROR"):
        return f"A fatal error occurred during testing. Error: {error}\n\nPlease analyze the error and submit a corrected patch."

    if result == "FAILED":
        passed = last_feedback.get('passed_tests_count', 0)
        total = last_feedback.get('total_tests_count', 0)

        test_details = last_feedback.get('details', [])

        feedback_parts = []
        for i, detail in enumerate(test_details):
            test_num = i + 1
            test_result_status = detail.get('result', 'UNKNOWN')
            test_stdout = detail.get('stdout', '').strip()
            test_stderr = detail.get('stderr', '').strip()

            if len(test_stdout) > MAX_LOG_LENGTH:
                test_stdout = test_stdout[
                                  :MAX_LOG_LENGTH] + f"\n... (truncated, original length: {len(detail.get('stdout', ''))} characters)"
            if len(test_stderr) > MAX_LOG_LENGTH:
                test_stderr = test_stderr[
                                  :MAX_LOG_LENGTH] + f"\n... (truncated, original length: {len(detail.get('stderr', ''))} characters)"

            if test_result_status == "PASSED":
                continue
            else:  # FAILED or EXECUTION_FAILED or ERROR
                log_content_for_test = ""
                if test_result_status == "PASSED":
                    log_content_for_test += "[PASS]"
                else:
                    log_content_for_test += "[FAIL]"
                if test_stdout:
                    log_content_for_test += f"\\n<stdout>\\n{test_stdout}\\n</stdout>"
                if test_stderr:
                    log_content_for_test += f"\\n<stderr>\\n{test_stderr}\\n</stderr>"

                if log_content_for_test:
                    feedback_parts.append(
                        f"<reproduction_test_{test_num}_result>{log_content_for_test}\\n</reproduction_test_{test_num}_result>"
                    )
                else:
                    feedback_parts.append(
                        f"<reproduction_test_{test_num}_result>\\nNo logs were produced for this failed test.\\n</reproduction_test_{test_num}_result>"
                    )

        combined_feedback_logs = "\\n\\n".join(
            feedback_parts) if feedback_parts else "\\nNo specific test logs were captured for failed tests."

        return f"""Your patch is incorrect. Only {passed} of {total} tests passed.

Analyze the logs below, paying close attention to the `FAIL` and `ERROR` sections from `pytest` for each failed test.
Then, fix the code and submit a new patch.

{combined_feedback_logs}
"""

    # Default/fallback message
    return "Your previous attempt did not resolve the issue. Please try again."


def _extract_json_from_response(response_text: str) -> str:
    """Extracts a JSON string from a response wrapped in triple backticks, returning the last one if multiple are found."""
    blocks = re.findall(r'```(?:json)?\s*([\s\S]*?)\s*```', response_text, re.DOTALL)

    for block in reversed(blocks):
        block = block.strip()
        if block.startswith('{') or block.startswith('['):
            return block

    raise ValueError("No JSON object or array found in the LLM response.")


@retry(wait=wait_random_exponential(min=1, max=60), stop=stop_after_attempt(10))
async def _call_llm(messages: List[Dict[str, str]], model: str) -> Tuple[str, Optional[Dict]]:
    """Calls the LLM API and returns the response content and token usage."""
    logger.info(f"Calling LLM model: {model}")
    client = openai.AsyncOpenAI(
        base_url="https://api.deepseek.com/v1",
        timeout=httpx.Timeout(600.0),
    )
    try:
        response = await client.chat.completions.create(
            model=model,
            messages=messages,
            max_tokens=8192,
        )
        if not response.choices:
            logger.warning(f"LLM call returned no choices for model: {model}")
            raise ValueError("LLM response choices array is empty.")
        content = response.choices[0].message.content
        usage = response.usage
        usage_dict = usage.model_dump() if usage else None
        logger.debug(f"LLM response received: {content}")
        return content, usage_dict
    except Exception as e:
        logger.error(f"LLM call failed: {e}")
        raise


class FixPipeline:
    """
    A fixed-step pipeline to automatically repair bugs in SWE-bench instances.
    """

    def __init__(self, model_name: str = "gpt-4-turbo-2024-04-09", output_dir: Path = Path("./repair_output_pipeline"),
                 skip_feedback: bool = False, gold_testing_patch: bool = False):
        self.model_name = model_name
        self.docker_manager = get_docker_manager()
        self.output_dir = output_dir
        self.output_dir.mkdir(parents=True, exist_ok=True)
        self.skip_feedback = skip_feedback
        self.gold_testing_patch = gold_testing_patch

    async def _execute_command_in_container(self, container_info: ContainerInfo, command: str) -> \
            Dict[str, Any]:
        """Executes a command in the specified container."""
        logger.info(f"Executing in {container_info.container_name}: {command}")
        result = self.docker_manager.execute_command(container_info, command)
        if result["status"] != "success":
            err_msg = result.get('error_message') or result.get('data', {}).get('stderr', 'Unknown error')
            raise RuntimeError(f"Command failed: {command}\nError: {err_msg}")
        return result["data"]

    async def _export_diff(self, container_info: ContainerInfo) -> str:
        """
        Exports the git diff of the current changes, reverting any modifications to test files.
        """
        logger.info(f"[{container_info.container_name}] Exporting git diff...")

        # 1. Check for modified files and revert test files
        check_changes_cmd = "git status --porcelain"
        result = await self._execute_command_in_container(container_info, check_changes_cmd)
        changed_files_output = result.get("stdout", "").strip()

        if changed_files_output:
            changed_files = changed_files_output.split("\n")
            for line in changed_files:
                parts = line.strip().split()
                if len(parts) > 1:
                    status_code = parts[0]
                    file_path = parts[-1]
                    file_path_lower = file_path.lower()
                    path_parts = file_path_lower.split('/')
                    filename = path_parts[-1] if path_parts else ''

                    is_test_file = False
                    # Check if any directory component is 'test' or 'tests'.
                    if any(part in ('test', 'tests') for part in path_parts[:-1]):
                        is_test_file = True

                    # Check filename conventions
                    if not is_test_file and (filename.startswith('test_') or filename.endswith('_test.py')):
                        is_test_file = True

                    if is_test_file:
                        # Exclude pytest's internal source code from being flagged as a test file.
                        if '_pytest' in path_parts:
                            continue

                        logger.info(f"Reverting changes to test file: {file_path}")
                        if status_code == "??":
                            await self._execute_command_in_container(container_info, f"git clean -f -- '{file_path}'")
                        else:
                            await self._execute_command_in_container(container_info, f"git checkout -- '{file_path}'")

        # 2. Stage changes and create patch
        patch_path = "/root/model.patch"
        submit_cmd = f"git add -A && git diff --cached > {patch_path}"
        await self._execute_command_in_container(container_info, submit_cmd)

        # 3. Read the patch content
        read_patch_cmd = f"cat {patch_path}"
        patch_content_result = await self._execute_command_in_container(container_info, read_patch_cmd)

        # 4. Clean up the patch file
        await self._execute_command_in_container(container_info, f"rm {patch_path}")

        patch_content = patch_content_result.get("stdout", "")
        if patch_content:
            logger.info(f"Generated Git Diff:\n{patch_content}")
        return patch_content

    async def _apply_modifications(self, container_info: ContainerInfo, modifications: List[Dict]) -> Tuple[
        bool, Optional[Dict]]:
        """
        Applies a list of content modifications to files in the container.
        Returns:
            A tuple containing:
            - A boolean indicating success.
            - A dictionary with failure details if unsuccessful, otherwise None.
        """
        for mod in modifications:
            file_path_relative = mod.get('file_path')
            if not file_path_relative:
                return False, {"error": "missing_file_path", "modification": mod}

            file_path = os.path.join(container_info.repo_path_in_container, file_path_relative)

            # Check if the file is a test file and skip if it is
            file_path_lower = file_path_relative.lower()
            path_parts = file_path_lower.split('/')
            filename = path_parts[-1] if path_parts else ''

            is_test_file = False
            # Check if any directory component is 'test' or 'tests'.
            if any(part in ('test', 'tests') for part in path_parts[:-1]):
                is_test_file = True

            # Check filename conventions
            if not is_test_file and (filename.startswith('test_') or filename.endswith('_test.py')):
                is_test_file = True

            if is_test_file:
                # Exclude pytest's internal source code from being flagged as a test file.
                # If _pytest is in path_parts, then it's an internal pytest file,
                # which _export_diff chose *not* to revert.
                # So here, we also *don't skip* applying modifications to it,
                # aligning with _export_diff's selective handling.
                if '_pytest' in path_parts:
                    logger.debug(
                        f"File identified as _pytest internal, not skipping modification: {file_path_relative}")
                    pass  # Don't skip if it's _pytest internal
                else:
                    logger.info(f"Skipping modification to identified test file: {file_path_relative}")
                    continue  # Skip if it's a user test file

            # Read file
            try:
                read_result = await self._execute_command_in_container(container_info, f"cat {file_path}")
                original_content = read_result['stdout']
            except RuntimeError as e:
                return False, {"error": "read_failed", "file_path": file_path_relative, "details": str(e)}

            old_str = mod.get('old_str')
            new_str = mod.get('new_str')
            expected_replacements = mod.get('expected_replacements', 1)

            if old_str is None:
                return False, {"error": "missing_old_str", "modification": mod}
            if new_str is None:
                return False, {"error": "missing_new_str", "modification": mod}

            if old_str not in original_content:
                return False, {
                    "error": "old_str_not_found",
                    "modification": mod,
                    "original_content": original_content,
                }

            # Determine how many replacements to make based on expected_replacements
            modified_content = original_content.replace(old_str, new_str, expected_replacements)

            # Write file back using a heredoc to avoid escaping issues.
            try:
                write_command = f"cat <<'EOF' > {file_path}\n{modified_content}\nEOF"
                await self._execute_command_in_container(container_info, write_command)
            except Exception as e:
                return False, {"error": "write_failed", "file_path": file_path_relative, "details": str(e)}

        return True, None

    async def _execute_multi_tests(self,
                                   patch_content: str,
                                   reproduction_test: Union[str | Dict[str, Any], List[str | Dict[str, Any]]],
                                   env_service: EnvironmentService,
                                   instance: Dict[str, Any]) -> Dict[str, Any]:

        """在独立容器中执行多个测试，返回结构化结果"""

        if not isinstance(reproduction_test, list):
            reproduction_test = [reproduction_test]

        passed_count = 0
        total_tests = len(reproduction_test)
        all_stdout, all_stderr, per_test_feedback = [], [], []
        is_fatal_error = False
        fatal_error_details = {}

        for i, test_content in enumerate(reproduction_test):
            if isinstance(test_content, str):
                logger.warning("Please use the new format dict with 'test_case' key and 'test_result_before_patch_key'")
                test_content = {
                    "test_case": test_content,
                    "test_result_before_patch": ""
                }
            test_case = test_content["test_case"]
            test_result_before_patch = test_content["test_result_before_patch"]
            if test_result_before_patch and test_result_before_patch.strip() != "Issue Reproduced":
                # 只有在 buggy 版本上失败的用例才进行 feedback
                logger.info(
                    f"[{instance['instance_id']}] Reproduction test failed to reproduce in buggy version. Continue to next reproduction test.")
                continue

            logger.info(f"Running test {i + 1}/{total_tests}")
            test_instance_id = None
            try:
                test_container_info, test_instance_id = env_service.create_isolated_test_container()
                env_service.set_docker_mode(test_container_info, instance)

                success, message = env_service.apply_patch_in_isolated_container(patch_content, test_container_info)
                if not success:
                    logger.error(f"应用补丁失败: {message}")
                    is_fatal_error = True
                    fatal_error_details = {"result": "PATCH_APPLY_FAILED", "error": message}
                    break  # Stop if patch can't be applied

                test_result = env_service.run_execute_test(test_case, "reproduction_test",
                                                           use_isolated_container=False)

                if test_result["result"] == "Success":
                    output = test_result.get("output", {})
                    exit_code = output.get("return_code", -1)
                    stdout = output.get("stdout", "")
                    stderr = output.get("stderr", "")
                    if exit_code == 0:
                        passed_count += 1
                        per_test_feedback.append({"result": "PASSED", "stdout": stdout, "stderr": stderr})
                    else:
                        per_test_feedback.append(
                            {"result": "FAILED", "exit_code": exit_code, "stdout": stdout, "stderr": stderr})
                    all_stdout.append(f"--- Test {i + 1}/{total_tests} ---\n{stdout}")
                    all_stderr.append(f"--- Test {i + 1}/{total_tests} ---\n{stderr}")
                else:
                    error_str = str(test_result)
                    per_test_feedback.append({"result": "EXECUTION_FAILED", "error": error_str})
                    all_stderr.append(f"--- Test {i + 1}/{total_tests} ---\nEXECUTION FAILED: {error_str}")

            except Exception as e:
                logger.error(f"an exception occurred during test {i + 1}: {e}")
                is_fatal_error = True
                fatal_error_details = {"result": "ERROR", "error": str(e)}
                break
            finally:
                if test_instance_id:
                    self.docker_manager.cleanup_instance(test_instance_id)

        # Aggregate results
        combined_stdout = "\n\n".join(all_stdout)
        combined_stderr = "\n\n".join(all_stderr)

        result = {
            "passed_tests_count": passed_count,
            "total_tests_count": total_tests,
            "stdout": combined_stdout,
            "stderr": combined_stderr,
            "details": per_test_feedback
        }

        if is_fatal_error:
            result["result"] = fatal_error_details["result"]
            result["error"] = fatal_error_details.get("error")
        elif passed_count == total_tests:
            result["result"] = "PASSED"
            logger.info(f"所有测试通过！ ({passed_count}/{total_tests})")
        else:
            result["result"] = "FAILED"
            logger.info(f"测试失败 ({passed_count}/{total_tests} passed)")

        return result

    async def _locate_suspicious_files(self, instance: Dict[str, Any], container_info: ContainerInfo,
                                       messages: List[Dict], token_usages: List[Dict]) -> List[str]:
        """Step 1: Locate suspicious files using the LLM."""
        instance_id = instance['instance_id']
        logger.info(f"[{instance_id}] Step 1: Locating suspicious files...")
        find_command = f"find /testbed -type f -name '*.py'"
        find_output = await self._execute_command_in_container(container_info, find_command)
        file_structure = _truncate_text(find_output["stdout"], 20000)

        prompt = LOCALIZATION_PROMPT_TEMPLATE.format(
            issue_description=instance["problem_statement"],
            file_structure=file_structure
        )
        user_message = {"role": "user", "content": prompt}
        messages.append(user_message)

        response_text, usage = "", None
        try:
            response_text, usage = await _call_llm(messages, self.model_name)
            messages.append({"role": "assistant", "content": response_text})
            if usage:
                token_usages.append(usage)

            json_string = _extract_json_from_response(response_text)
            suspicious_files = json.loads(json_string)
            if not isinstance(suspicious_files, list) or not all(isinstance(f, str) for f in suspicious_files):
                raise ValueError("LLM did not return a JSON list.")
            logger.info(f"[{instance_id}] Found suspicious files: {suspicious_files}")
            return suspicious_files
        except (json.JSONDecodeError, ValueError) as e:
            logger.error(
                f"[{instance_id}] Failed to parse suspicious files from LLM response: {e}\nResponse: {response_text}")
            return []

    async def _generate_changes(
            self,
            problem_statement: str,
            file_contents: str,
            messages: List[Dict],
            token_usages: List[Dict],
            iteration: int,
            feedback_history: List[Dict]
    ) -> Optional[List[Dict]]:
        """Generates code modifications based on the current context and history."""
        if iteration == 0:
            prompt = REPAIR_PROMPT_TEMPLATE_INITIAL.format(
                problem_statement=problem_statement,
                file_contents=file_contents,
                format_instructions=JSON_FORMAT_INSTRUCTIONS_REPAIR
            )
        else:
            last_feedback = feedback_history[-1]
            feedback_message = _create_feedback_message(last_feedback)
            prompt = REPAIR_PROMPT_TEMPLATE_ITERATIVE.format(
                feedback_message=feedback_message,
                file_contents=file_contents,
                format_instructions=JSON_FORMAT_INSTRUCTIONS_REPAIR
            )

        messages.append({"role": "user", "content": prompt})

        response_text, usage = await _call_llm(messages, self.model_name)
        messages.append({"role": "assistant", "content": response_text})
        if usage:
            token_usages.append(usage)

        try:
            response_json = _extract_json_from_response(response_text)
            modifications = json.loads(response_json)
            if isinstance(modifications, list):
                return modifications
        except (json.JSONDecodeError, ValueError, AttributeError) as e:
            logger.warning(f"LLM response did not contain valid 'modifications' list. Error: {e}")

        return None

    async def run(self, instance: Dict[str, Any]) -> Dict[str, Any]:
        """Runs the entire fix pipeline for a single instance."""
        instance_id = instance["instance_id"]
        main_container_info: Optional[ContainerInfo] = None
        final_patch, patch_content, status = "", "", "PIPELINE_ERROR"

        # State for trajectory
        locate_messages: List[Dict] = []
        repair_messages: List[Dict] = []
        token_usages: List[Dict] = []
        feedback_history: List[Dict] = []

        try:
            logger.info(f"[{instance_id}] Building and starting main container...")
            main_container_info = self.docker_manager.build_and_start_container(
                swebench_data=instance, force_rebuild=False, run_id=f"fix_pipeline_main"
            )
            logger.info(f"[{instance_id}] Main container started: {main_container_info.container_name}")

            env_service = EnvironmentService()
            env_service.set_docker_mode(main_container_info, instance)
            env_service.set_base_path(main_container_info.repo_path_in_container)
            env_service.set_inject_dir(main_container_info.repo_path_in_container)

            suspicious_files = await self._locate_suspicious_files(instance, main_container_info, locate_messages,
                                                                   token_usages)
            if not suspicious_files:
                status = "LOCALIZATION_FAILED"
                raise RuntimeError("Could not identify suspicious files.")

            file_contents = ""
            for file_path in suspicious_files:
                try:
                    content_data = await self._execute_command_in_container(main_container_info, f"cat {file_path}")
                    file_contents += f"--- Content of {file_path} ---\n"
                    file_contents += _truncate_text(content_data["stdout"], MAX_FILE_CONTENT_LENGTH)
                    file_contents += "\n\n"
                except RuntimeError as e:
                    logger.warning(f"Could not read suspicious file {file_path}: {e}")

            if not file_contents:
                status = "NO_FILES_READ"
                raise RuntimeError("Could not read content of any suspicious file.")

            for i in range(MAX_ITERATIONS):
                logger.info(f"[{instance_id}] Starting repair iteration {i + 1}/{MAX_ITERATIONS}...")

                modifications = await self._generate_changes(
                    problem_statement=instance["problem_statement"],
                    file_contents=file_contents,
                    messages=repair_messages,
                    token_usages=token_usages,
                    iteration=i,
                    feedback_history=feedback_history,
                )

                # If no modifications were generated, attempt recovery
                recovery_attempts = 0
                MAX_RECOVERY_ATTEMPTS = 5
                while not modifications and recovery_attempts < MAX_RECOVERY_ATTEMPTS:
                    recovery_attempts += 1
                    logger.warning(f"[{instance_id}] No valid modifications generated. "
                                   f"Starting recovery attempt {recovery_attempts}/{MAX_RECOVERY_ATTEMPTS}.")

                    recovery_prompt = NO_MODIFICATIONS_RECOVERY_TEMPLATE.format(
                        format_instructions=JSON_FORMAT_INSTRUCTIONS_REPAIR,
                    )

                    # Append recovery prompt to the main conversation history
                    user_message = {"role": "user", "content": recovery_prompt}
                    repair_messages.append(user_message)

                    response_text, usage = await _call_llm(repair_messages, self.model_name)

                    # Append LLM response to the main conversation history
                    assistant_message = {"role": "assistant", "content": response_text}
                    repair_messages.append(assistant_message)

                    if usage:
                        token_usages.append(usage)

                    try:
                        response_json = _extract_json_from_response(response_text)
                        new_modifications = json.loads(response_json)

                        if isinstance(new_modifications, list):
                            logger.info(
                                f"[{instance_id}] Successfully generated modifications during recovery attempt {recovery_attempts}.")
                            modifications = new_modifications
                            # Successfully recovered, break from recovery loop
                            break
                        else:
                            logger.warning(f"[{instance_id}] Recovery attempt {recovery_attempts} failed: "
                                           f"LLM did not return a list of modifications.")
                    except Exception as e:
                        logger.error(
                            f"[{instance_id}] Error parsing response during recovery attempt {recovery_attempts}: {e}")

                if not modifications:
                    logger.warning(f"[{instance_id}] Failed to generate modifications after "
                                   f"{MAX_RECOVERY_ATTEMPTS} recovery attempts. Stopping.")
                    status = "NO_MODIFICATIONS_GENERATED"
                    break

                # Apply modifications to the main container to generate a diff
                success, result = await self._apply_modifications(main_container_info, modifications)

                # If application fails with 'old_str_not_found', start recovery loop
                recovery_attempts = 0
                MAX_RECOVERY_ATTEMPTS = 5
                while not success and result and result.get(
                        "error") == "old_str_not_found" and recovery_attempts < MAX_RECOVERY_ATTEMPTS:
                    recovery_attempts += 1
                    logger.warning(
                        f"[{instance_id}] 'old_str' not found. "
                        f"Starting recovery attempt {recovery_attempts}/{MAX_RECOVERY_ATTEMPTS}."
                    )

                    failed_mod = result["modification"]
                    original_content = result["original_content"]
                    file_path = failed_mod['file_path']
                    old_str_to_find = failed_mod['old_str']

                    # --- Fuzzy match and snippet extraction logic ---
                    file_lines = original_content.splitlines()
                    old_str_lines = old_str_to_find.splitlines()
                    search_key = ""
                    if old_str_lines:
                        # Use the longest non-empty line from old_str as the fuzzy search key
                        search_key = max((line.strip() for line in old_str_lines if line.strip()), key=len, default="")

                    snippet = None
                    if search_key:
                        # Find the best matching line in the original file
                        best_match = difflib.get_close_matches(search_key, file_lines, n=1, cutoff=0.6)
                        if best_match:
                            match_line = best_match[0]
                            try:
                                match_index = [i for i, line in enumerate(file_lines) if line == match_line][0]
                                window = 15  # 15 lines before and after
                                start = max(0, match_index - window)
                                end = min(len(file_lines), match_index + window + 1)

                                snippet_lines = [f"{i + 1:4d}: {line}" for i, line in
                                                 enumerate(file_lines[start:end], start=start)]
                                snippet = "\n".join(snippet_lines)
                            except IndexError:
                                # This should not happen if best_match[0] is from file_lines
                                pass
                    # --- End of snippet logic ---

                    if snippet:
                        recovery_prompt = PATCH_APPLICATION_FAILED_TEMPLATE.format(
                            file_path=file_path,
                            file_snippet=snippet,
                            format_instructions=JSON_FORMAT_INSTRUCTIONS_REPAIR,
                        )
                    else:
                        # Fallback to sending truncated full content if no good snippet found
                        recovery_prompt = PATCH_APPLICATION_FAILED_FALLBACK_TEMPLATE.format(
                            file_path=file_path,
                            full_file_content=_truncate_text(original_content, 10000),
                            format_instructions=JSON_FORMAT_INSTRUCTIONS_REPAIR,
                        )

                    # Append recovery prompt to the main conversation history
                    user_message = {"role": "user", "content": recovery_prompt}
                    repair_messages.append(user_message)

                    response_text, usage = await _call_llm(repair_messages, self.model_name)

                    # Append LLM response to the main conversation history
                    assistant_message = {"role": "assistant", "content": response_text}
                    repair_messages.append(assistant_message)

                    if usage:
                        token_usages.append(usage)

                    try:
                        response_json = _extract_json_from_response(response_text)
                        new_modifications = json.loads(response_json)

                        if new_modifications:
                            logger.info(f"[{instance_id}] Got new modifications from recovery. Retrying application.")
                            modifications = new_modifications
                            success, result = await self._apply_modifications(main_container_info, modifications)
                        else:
                            logger.warning(
                                f"[{instance_id}] Recovery attempt failed: LLM did not return new modifications.")
                            break
                    except Exception as e:
                        logger.error(f"[{instance_id}] Error during recovery attempt: {e}", exc_info=True)
                        break

                # Check for success after potential recovery loop
                if not success:
                    error_message = f"Failed to apply modifications: {result}"
                    logger.error(f"[{instance_id}] {error_message}. Moving to next iteration.")
                    feedback_history.append({"stdout": "", "stderr": str(result)})
                    # No need to revert, as apply failed.
                    continue

                # Export the patch from the main container
                patch_content = await self._export_diff(main_container_info)

                if self.skip_feedback:
                    final_patch = patch_content
                    status = "PATCH_GENERATED"
                    logger.info(f"[{instance_id}] --skip-feedback enabled. Exporting patch and finishing.")
                    break

                # Revert changes in the main container to keep it clean for the next iteration
                logger.info(f"[{instance_id}] Reverting changes in main container...")
                await self._execute_command_in_container(main_container_info, "git reset --hard HEAD")

                if not patch_content:
                    logger.warning(f"[{instance_id}] Generated patch was empty. Moving to next iteration.")
                    feedback_history.append({"stdout": "", "stderr": "Generated patch was empty."})
                    continue

                # Run tests in an isolated container
                logger.info(f"[{instance_id}] 执行多测试验证 (迭代 {i + 1}/{MAX_ITERATIONS})...")

                # 根据 gold_testing_patch 参数选择测试方法
                if self.gold_testing_patch:
                    # 使用 SWE-Bench 的 run_instance 方法进行验证
                    logger.info(f"[{instance_id}] 使用 gold testing patch 进行验证")

                    # 创建 TestSpec，设置 PASS_TO_PASS 为 []，只验证 FAIL_TO_PASS
                    test_spec = make_test_spec(
                        cast(SWEbenchInstance, instance),
                        namespace=None,
                        instance_image_tag="latest",
                        env_image_tag="latest",
                        arch="x86_64"
                    )
                    # 强制设置 PASS_TO_PASS 为空列表
                    test_spec.PASS_TO_PASS = []

                    # 创建 pred 字典
                    pred = {
                        KEY_INSTANCE_ID: instance_id,
                        KEY_PREDICTION: patch_content,
                        KEY_MODEL: self.model_name,
                    }

                    # 调用 swebench 的 run_instance
                    client = docker.from_env()
                    # 在 run_id 中加入迭代编号，避免多次迭代复用之前的结果
                    run_id = f"fix_pipeline_gold_testing_{instance_id}_iter{i}"

                    try:
                        result = run_instance(
                            test_spec=test_spec,
                            pred=pred,
                            rm_image=False,
                            force_rebuild=False,
                            client=client,
                            run_id=run_id,
                            timeout=1800,
                        )

                        # 读取测试输出日志
                        log_dir = RUN_EVALUATION_LOG_DIR / run_id / self.model_name.replace("/", "__") / instance_id
                        test_output_path = log_dir / "test_output.txt"

                        combined_stdout = ""
                        combined_stderr = ""

                        if test_output_path.exists():
                            with open(test_output_path, "r", encoding="utf-8") as f:
                                test_output = f.read()
                                combined_stdout = test_output
                                # 不需要重复输出两次
                                # combined_stderr = test_output

                        # 解析结果并转换为与 _execute_multi_tests 相同的格式
                        if result["completed"]:
                            if result["resolved"]:
                                # 所有 FAIL_TO_PASS 测试都通过了
                                test_result = {
                                    "result": "PASSED",
                                    "passed_tests_count": len(test_spec.FAIL_TO_PASS),
                                    "total_tests_count": len(test_spec.FAIL_TO_PASS),
                                    "stdout": combined_stdout,
                                    "stderr": combined_stderr,
                                    "details": [
                                        {"result": "PASSED", "stdout": combined_stdout, "stderr": combined_stderr} for _
                                        in
                                        test_spec.FAIL_TO_PASS]
                                }
                            else:
                                # 部分测试失败
                                test_result = {
                                    "result": "FAILED",
                                    "passed_tests_count": 0,  # swebench 返回的是 resolved 标志，不提供详细通过数
                                    "total_tests_count": len(test_spec.FAIL_TO_PASS),
                                    "stdout": combined_stdout,
                                    "stderr": combined_stderr,
                                    "details": [
                                        {"result": "FAILED", "stdout": combined_stdout, "stderr": combined_stderr} for _
                                        in
                                        test_spec.FAIL_TO_PASS]
                                }
                        else:
                            # 执行失败
                            test_result = {
                                "result": "ERROR",
                                "passed_tests_count": 0,
                                "total_tests_count": len(test_spec.FAIL_TO_PASS),
                                "stdout": combined_stdout,
                                "stderr": combined_stderr,
                                "details": [{"result": "EXECUTION_FAILED", "error": "Execution failed",
                                             "stdout": combined_stdout, "stderr": combined_stderr}]
                            }
                    except Exception as e:
                        logger.error(f"[{instance_id}] swebench.run_instance 执行失败: {e}")
                        test_result = {
                            "result": "ERROR",
                            "passed_tests_count": 0,
                            "total_tests_count": len(test_spec.FAIL_TO_PASS),
                            "stdout": "",
                            "stderr": str(e),
                            "details": [{"result": "EXECUTION_FAILED", "error": str(e)}]
                        }
                else:
                    # 使用 instance 中的 reproduction_test
                    logger.info(f"[{instance_id}] 使用 reproduction_test")

                    # 使用 _execute_multi_tests 方法
                    test_result = await self._execute_multi_tests(
                        patch_content,
                        instance["reproduction_test"],
                        env_service,
                        instance
                    )

                # 添加到反馈历史
                history_entry = {
                    "iteration": i,
                    "patch": patch_content,
                    "passed_tests_count": test_result["passed_tests_count"],
                    "total_tests_count": test_result["total_tests_count"],
                    "details": test_result["details"],
                    "result": test_result["result"],
                    "stdout": test_result["stdout"],
                    "stderr": test_result["stderr"]
                }

                if "error" in test_result:
                    history_entry["error"] = test_result["error"]

                feedback_history.append(history_entry)

                # 检查是否所有测试都通过了
                if test_result["result"] == "PASSED":
                    logger.info(f"[{instance_id}] 所有测试通过！停止迭代")
                    final_patch = patch_content
                    status = "PASSED"
                    break
                else:
                    logger.info(
                        f"[{instance_id}] 测试失败 ({test_result['passed_tests_count']}/{test_result['total_tests_count']} 通过)")

                # 如果是最后一次迭代，选择最佳结果
                if i == MAX_ITERATIONS - 1:
                    if feedback_history:
                        best_iteration = max(feedback_history, key=lambda x: x.get('passed_tests_count', 0))
                        final_patch = best_iteration["patch"]
                        status = "MAX_ITERATIONS_REACHED"
                        logger.info(
                            f"[{instance_id}] 选择最佳结果: {best_iteration['passed_tests_count']}/{best_iteration['total_tests_count']} 测试通过")
                    break

            else:  # This else belongs to the for loop, executed if the loop finishes without break
                # 用最后一次的作为 final_patch
                final_patch = patch_content
                status = "MAX_ITERATIONS_REACHED"

        except Exception as e:
            logger.error(f"[{instance_id}] An unhandled error occurred in the pipeline: {e}", exc_info=True)
            status = status if status != "PIPELINE_ERROR" else "UNHANDLED_ERROR"
        finally:
            # Save trajectory regardless of outcome
            traj_file = self.output_dir / f"{instance_id}.traj"
            try:
                traj_data = {
                    "instance_id": instance_id,
                    "locate_messages": locate_messages,
                    "repair_messages": repair_messages,
                    "token_usages": token_usages,
                    "feedback_history": feedback_history,
                }
                with open(traj_file, "w", encoding="utf-8") as f:
                    json.dump(traj_data, f, indent=2)
                logger.info(f"[{instance_id}] Trajectory saved to {traj_file}")
            except Exception as traj_e:
                logger.error(f"[{instance_id}] Failed to save trajectory file: {traj_e}")

            if main_container_info:
                try:
                    # The main container's instance ID is the original one
                    self.docker_manager.cleanup_instance(instance_id=instance_id)
                    logger.info(f"[{instance_id}] Cleaned up main container.")
                except Exception as e:
                    logger.error(f"[{instance_id}] Error cleaning up main container: {e}")

        # 计算最佳结果的测试统计信息
        best_passed_count = 0
        best_total_count = 0

        if feedback_history:
            best_iteration = max(feedback_history, key=lambda x: x.get('passed_tests_count', 0))
            best_passed_count = best_iteration.get('passed_tests_count', 0)
            best_total_count = best_iteration.get('total_tests_count', 0)

        return {
            "instance_id": instance_id,
            "model_name_or_path": self.model_name,
            "model_patch": final_patch or "",
            "test_result": status,
            "passed_tests_count": best_passed_count,
            "total_tests_count": best_total_count,
        }


def read_jsonl(file_path: str) -> List[Dict[str, Any]]:
    """Reads a JSONL file."""
    with open(file_path, "r", encoding="utf-8") as f:
        return [json.loads(line) for line in f if line.strip()]


async def main():
    """Main function to run the fix pipeline."""
    parser = argparse.ArgumentParser(description='Run a fixed-step repair pipeline.')
    parser.add_argument('--instance_ids', nargs='+', help='Specific instance IDs to process.', default=None)
    parser.add_argument('--start', type=int, help='Start index of instances to process(inclusive).', default=None)
    parser.add_argument('--end', type=int, help='End index of instances to process(inclusive).', default=None)
    parser.add_argument('--model_name', type=str, help='The OpenAI model to use.', default="gpt-4-turbo-2024-04-09")
    parser.add_argument('--skip-feedback', action='store_true',
                        help='If specified, skip feedback and iteration, and output the first generated patch.')
    parser.add_argument('--gold-testing-patch', action='store_true',
                        help='If specified, use FAIL_TO_PASS tests and test_patch from SWE-Bench dataset for validation.')
    args = parser.parse_args()

    instances = read_jsonl("data/swebench-lite-mixed.jsonl")

    if args.instance_ids:
        instances = [inst for inst in instances if inst["instance_id"] in args.instance_ids]
    elif args.start is not None or args.end is not None:
        start = args.start or 0
        end = args.end or len(instances) - 1
        instances = instances[start:end + 1]

    logger.info(f"Total instances to process: {len(instances)}")
    output_dir = Path("./repair_output_pipeline")
    pipeline = FixPipeline(model_name=args.model_name, output_dir=output_dir, skip_feedback=args.skip_feedback,
                           gold_testing_patch=args.gold_testing_patch)

    for i, instance in enumerate(instances):
        instance_id = instance["instance_id"]
        logger.info(f"\n{'=' * 80}\nProcessing instance {i + 1}/{len(instances)}: {instance_id}\n{'=' * 80}")

        output_file = output_dir / f"{instance_id}.json"
        if output_file.exists():
            logger.info(f"Instance {instance_id} already processed. Skipping.")
            continue

        result = await pipeline.run(instance)
        with open(output_file, "w", encoding="utf-8") as f:
            json.dump(result, f, indent=2, ensure_ascii=False)
        logger.info(f"Finished processing instance {instance_id}. Result: {result['test_result']}")


if __name__ == "__main__":
    if not os.getenv("OPENAI_API_KEY"):
        print("Please set the OPENAI_API_KEY and OPENAI_API_BASE environment variables.")
    else:
        asyncio.run(main())
