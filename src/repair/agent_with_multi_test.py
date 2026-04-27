# 基于反馈迭代的修复 agent，基于 langgraph 来实现
# 根据 BRT 来进行反馈迭代
import argparse
import asyncio
import json
import logging
import os
import random
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, Any, List, Optional, Union

from langchain_core.messages import HumanMessage, SystemMessage, BaseMessage, ToolMessage
from langchain_openai import ChatOpenAI
from langgraph.graph import StateGraph, END

from .tools import bash, submit, text_editor
from ..docker_container_manager import get_docker_manager, ContainerInfo
from ..environment_service import EnvironmentService
from ..tools.common import set_container_info, set_dir_name

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

os.environ["OPENAI_API_BASE"] = "YOUR_OPENAI_ENDPOINT_HERE"
os.environ["OPENAI_API_KEY"] = "YOUR_API_KEY_HERE"

SYSTEM_PROMPT = """You are an expert software engineer tasked with fixing issue in code repositories."""


async def initialize_llm_with_tools():
    """Initialize global llm_with_tools with bash tool only"""

    # Only use bash tool as requested
    all_tools = [bash, submit, text_editor]

    # Create tools by name mapping
    tools_by_name = {}
    for tool in all_tools:
        if hasattr(tool, 'name') and tool.name:
            tools_by_name[tool.name] = tool
        elif hasattr(tool, '__name__') and tool.__name__:
            tools_by_name[tool.__name__] = tool

    llm = ChatOpenAI(
        # model="qwen3-coder-plus",
        model="deepseek-chat",
        # model="glm-4.6",
        # model="gpt-5.1-codex-mini",
        # model="deepseek-v3.1",
        # max_tokens=32768,
        # temperature for qwen3-coder
        # temperature=0.7,
        # temperature for deepseek-v3.1
        # temperature=0.6,
        # temperature for glm-4.6
        temperature=1.0,
        # top_p for qwen3-coder
        # top_p=0.8,
        # top_p for deepseek-v3.1 and glm-4.6
        top_p=0.95,
        max_retries=10,
        timeout=600
    )

    # Bind tools to LLM
    llm_with_tools = llm.bind_tools(all_tools)

    return llm, llm_with_tools, tools_by_name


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

            MAX_LOG_LENGTH = 5000
            if len(test_stdout) > MAX_LOG_LENGTH:
                test_stdout = test_stdout[:MAX_LOG_LENGTH] + f"\n... (truncated, original length: {len(detail.get('stdout', ''))} characters)"
            if len(test_stderr) > MAX_LOG_LENGTH:
                test_stderr = test_stderr[:MAX_LOG_LENGTH] + f"\n... (truncated, original length: {len(detail.get('stderr', ''))} characters)"

            if test_result_status == "PASSED":
                continue
            else: # FAILED or EXECUTION_FAILED or ERROR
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

        combined_feedback_logs = "\\n\\n".join(feedback_parts) if feedback_parts else "\\nNo specific test logs were captured for failed tests."

        return f"""Your patch is incorrect. Only {passed} of {total} tests passed.

Analyze the logs below, paying close attention to the `FAIL` and `ERROR` sections from `pytest` for each failed test.
Then, fix the code and submit a new patch.

{combined_feedback_logs}
"""

    # Default/fallback message
    return "Your previous attempt did not resolve the issue. Please try again."


@dataclass
class RepairState:
    """修复状态"""
    instance: Dict[str, Any]
    instance_id: str
    repo: str
    problem_statement: str
    reproduction_test: Union[str, List[str]]
    base_commit: str
    patch: Optional[str] = None
    test_result: Optional[str] = None
    test_stdout: Optional[str] = None
    test_stderr: Optional[str] = None
    passed_tests_count: Optional[int] = None
    total_tests_count: Optional[int] = None
    patch_generation_iterations: int = 0
    max_patch_generation_iterations: int = 100
    feedback_iteration: int = 0
    max_feedback_iterations: int = 3
    container_info: Optional[ContainerInfo] = None
    env_service: Optional[EnvironmentService] = None
    feedback_history: List[Dict[str, Any]] = field(default_factory=list)
    messages: List[BaseMessage] = field(default_factory=list)
    skip_execution: bool = False


class RepairAgent:
    def __init__(self, model_name: str = "gpt-4"):
        self.model_name = model_name
        self.docker_manager = get_docker_manager()
        self.llm = None
        self.llm_with_tools = None
        self.tools_by_name = None
        self.graph = self._build_graph()

    async def initialize(self):
        """初始化 LLM with tools"""
        self.llm, self.llm_with_tools, self.tools_by_name = await initialize_llm_with_tools()
        logger.info("LLM with tools 初始化完成")

    async def _should_feedback(self, state: RepairState) -> str:
        """从 execute 节点判断下一步：根据测试结果决定是否反馈

        Returns:
            str: "repair" 或 "end"
        """
        # 如果测试通过，停止迭代
        if state.test_result == "PASSED":
            logger.info("测试已通过，停止迭代")
            return "end"

        # 如果测试失败，检查是否达到最大反馈迭代次数
        if state.feedback_iteration >= state.max_feedback_iterations:
            logger.info(f"达到最大反馈迭代次数 {state.max_feedback_iterations}，停止修复")
            return "end"

        # 测试失败，且未达到最大反馈迭代次数，返回修复阶段
        logger.info(f"测试失败，继续反馈迭代 {state.feedback_iteration}/{state.max_feedback_iterations}")
        return "repair"

    async def repair_node(self, state: RepairState) -> RepairState:
        """修复节点：调用 LLM 生成补丁"""
        logger.info(f"[{state.instance_id}] 开始修复迭代 (反馈迭代次数: {state.feedback_iteration})")

        if not self.llm or not self.llm_with_tools:
            await self.initialize()

        # 在反馈迭代开始时，清除旧补丁以生成新补丁
        # 这可以确保用于生成补丁的 while 循环能够被正确进入
        if state.feedback_iteration > 0:
            state.patch = None
            state.patch_generation_iterations = 0  # 为新的反馈尝试重置补丁生成计数器

        # 为了防止执行后的 container_info 被修改
        if state.container_info:
            state.env_service.set_docker_mode(state.container_info, state.instance)

        # 构建消息
        if state.feedback_iteration == 0:
            # 第一次尝试，没有反馈信息
            user_prompt = f"""Please help me fix the following issue in the code repository.

Your task is to make the minimal changes to non-tests files in the <working_directory> to ensure the <issue_description> is satisfied.
Noted that you DON'T have to create new tests or modify the existing testing logic or any of the tests in any way! Please follow these steps to resolve the issue:
1. First, explore the repository structure to understand the <issue_description> using the `Bash` tool
2. Read relevant files to locate the bug
3. Edit the source code of the repo to resolve the issue using the `TextEditor` tool
4. The edit should be minimal and focused on fixing the specific problem
Your thinking should be thorough and so it's fine if it's very long.
When you are confident in your fix, use the "Submit" tool to submit your patch

<issue_description>
{state.problem_statement}
</issue_description>

<working_directory>
/testbed
</working_directory>
"""

            if not state.skip_execution:
                # 添加 BRT 信息
                repro_tests = state.reproduction_test
                if not isinstance(repro_tests, list):
                    repro_tests = [repro_tests]

                tests_block = ""
                for i, test_content in enumerate(repro_tests):
                    tests_block += f"<reproduction_test_{i + 1}>\\n{test_content}\\n</reproduction_test_{i + 1}>\\n\\n"
                tests_block = tests_block.strip()

                num_tests = len(repro_tests)
                if num_tests > 1:
                    intro_text = f"Tests to reproduce the bug are provided below. Your goal is to write a patch that makes all {num_tests} of these tests pass."
                    validation_source_text = "the content of all `<reproduction_test_...>` blocks"
                    test_s_plural = "s"
                    are_is = "are"
                else:
                    intro_text = "A test to reproduce the bug is provided below. Your goal is to write a patch that makes this test pass."
                    validation_source_text = "the content of the `<reproduction_test_1>` block"
                    test_s_plural = ""
                    are_is = "is"

                user_prompt += f"""

{intro_text}

{tests_block}

**Validation Process:**
1. After you `Submit` your patch, {validation_source_text} will be concatenated and saved to `reproduction_test.py`.
2. The test{test_s_plural} will be executed with: `python -m pytest reproduction_test.py -v --tb=short`.

**Important Considerations:**
- The provided test{test_s_plural} {are_is} for bug reproduction only and {are_is} **not** part of the project's original test suite.
- If any test fails, analyze the output to improve your patch.
- In rare cases, the test{test_s_plural} themselves may be flawed. If you believe your fix is correct despite a test failure, `Submit` your patch again and justify your reasoning."""

            # 构造初始消息
            messages = [
                SystemMessage(content=SYSTEM_PROMPT),
                HumanMessage(content=user_prompt)
            ]

            # 将初始消息保存到 state
            state.messages = messages
        else:
            # Create and append feedback message from the last execution
            last_feedback = state.feedback_history[-1] if state.feedback_history else None
            feedback_content = _create_feedback_message(last_feedback)

            # Check if the last AI message had a 'Submit' tool call
            last_message = state.messages[-1] if state.messages else None
            submit_tool_call = None
            if last_message and hasattr(last_message, 'tool_calls') and last_message.tool_calls:
                for tool_call in last_message.tool_calls:
                    if tool_call.get('name') == 'Submit':
                        submit_tool_call = tool_call
                        break

            if submit_tool_call:
                # If the last action was a submit, provide feedback as a ToolMessage
                state.messages.append(ToolMessage(
                    content=feedback_content,
                    tool_call_id=submit_tool_call['id'],
                    name='Submit'
                ))
            else:
                # Otherwise, provide feedback as a HumanMessage
                state.messages.append(HumanMessage(content=feedback_content))

        try:
            while not state.patch and state.patch_generation_iterations <= state.max_patch_generation_iterations:
                try:
                    response = await self.llm_with_tools.ainvoke(
                        state.messages,
                        extra_body={
                            "top_k": 40,
                            "extend_fields": {
                                "top_k": 40,
                                "chat_template_kwargs": {
                                    "enable_thinking": False
                                }
                            }
                        },
                    )
                except Exception as e:
                    if "Received response with null value for `choices`" in str(e):
                        logger.warning(
                            f"[{state.instance_id}] Received null choices, retrying LLM call. Error: {e}")
                        wait_time = retry_delay + random.uniform(0, 1)
                        logger.info(f"[{state.instance_id}] Waiting for {wait_time:.2f} seconds before retrying.")
                        await asyncio.sleep(wait_time)
                        retry_delay = min(retry_delay * 2, 30)  # Double the delay, max 30 seconds
                        state.patch_generation_iterations += 1
                        continue
                    else:
                        raise e
                # Success invoke llm, reset retry_delay
                retry_delay = 1
                state.messages.append(response)

                if not hasattr(response, 'tool_calls') or not response.tool_calls:
                    logger.info(f"[{state.instance_id}] Model did not request a tool call. Prompting to continue.")
                    state.patch_generation_iterations += 1
                    if state.patch_generation_iterations <= state.max_patch_generation_iterations:
                        state.messages.append(HumanMessage(
                            content="Your task is not finished. Please continue to work on the fix by using the available tools. Once you have verified your changes, you must call the `Submit` tool to finalize the patch."
                        ))
                    continue

                for tool_call in response.tool_calls:
                    tool_name = tool_call['name']
                    tool_args = tool_call['args']
                    tool_func = self.tools_by_name.get(tool_name)

                    container_name = state.env_service.container_info.container_name if state.env_service.container_info else "N/A"
                    logger.info(
                        f"[{state.instance_id}] Executing tool {tool_name}: {tool_args} (Container: {container_name})")

                    if not tool_func:
                        logger.warning(f"Unknown tool: {tool_name}")
                        state.messages.append(
                            ToolMessage(content=f"Unknown tool: {tool_name}", tool_call_id=tool_call['id'],
                                        name=tool_name))
                        continue

                    try:
                        tool_result = tool_func.invoke(tool_args)
                        logger.info(f"[{state.instance_id}] Tool {tool_name} executed successfully: {tool_result}")

                        if tool_name == 'Submit':
                            if isinstance(tool_result, dict) and tool_result.get('status') == 'success':
                                logger.info(
                                    f"[{state.instance_id}] Submit successful. Extracting patch from tool result.")
                                if tool_result.get("patch"):
                                    state.patch = tool_result["patch"]
                                    logger.info(f"[{state.instance_id}] Successfully extracted patch.")
                                    break
                                else:
                                    error_msg = f"Submit succeeded, but no patch content found in tool result."
                                    logger.error(f"[{state.instance_id}] {error_msg}")
                                    state.messages.append(
                                        ToolMessage(content=error_msg, tool_call_id=tool_call['id'], name=tool_name))
                            else:
                                logger.warning(f"[{state.instance_id}] Submit tool failed: {tool_result}")
                                state.messages.append(
                                    ToolMessage(content=str(tool_result), tool_call_id=tool_call['id'],
                                                name=tool_name))
                        else:
                            state.messages.append(
                                ToolMessage(content=str(tool_result), tool_call_id=tool_call['id'], name=tool_name))

                    except Exception as e:
                        logger.error(f"Tool call failed {tool_name}: {e}")
                        state.messages.append(
                            ToolMessage(content=f"Error: {str(e)}", tool_call_id=tool_call['id'], name=tool_name))

                if state.patch:
                    break

            if not state.patch:
                state.patch_generation_iterations += 1

            if state.patch_generation_iterations > state.max_patch_generation_iterations:
                logger.warning(
                    f"[{state.instance_id}] Reached max patch generation iterations without a successful submission.")

        except Exception as e:
            logger.error(f"[{state.instance_id}] LLM invocation or tool processing failed: {e}")

        return state

    async def execution_node(self, state: RepairState) -> RepairState:
        """执行节点：在 Docker 容器中为每个测试独立运行"""
        logger.info(f"[{state.instance_id}] 开始执行测试验证 (反馈迭代 {state.feedback_iteration + 1})")

        if not state.patch:
            state.patch_generation_iterations = 0
            state.feedback_iteration += 1
            logger.error(f"[{state.instance_id}] 没有补丁可供测试")
            state.test_result = "FAILED"
            state.test_stderr = "FAILED to obtain the patch, please regenerate the patch."
            return state

        if state.skip_execution:
            repro_tests = state.reproduction_test if isinstance(state.reproduction_test, list) else [
                state.reproduction_test]
            num_tests = len(repro_tests)
            state.test_result = "PASSED"
            state.passed_tests_count = num_tests
            state.total_tests_count = num_tests
            logger.info(f"[{state.instance_id}] 跳过测试反馈！")
            state.feedback_history.append({
                "iteration": state.feedback_iteration,
                "patch": state.patch,
                "result": "PASSED",
            })
            return state

        repro_tests = state.reproduction_test
        if not isinstance(repro_tests, list):
            repro_tests = [repro_tests]

        passed_count = 0
        total_tests = len(repro_tests)
        state.total_tests_count = total_tests
        all_stdout, all_stderr, per_test_feedback = [], [], []
        is_fatal_error = False
        fatal_error_details = {}

        for i, test_content in enumerate(repro_tests):
            logger.info(f"[{state.instance_id}] Running test {i + 1}/{total_tests}")
            test_instance_id = None
            try:
                test_container_info, test_instance_id = state.env_service.create_isolated_test_container()
                state.env_service.set_docker_mode(test_container_info, state.instance)

                success, message = state.env_service.apply_patch_in_isolated_container(state.patch, test_container_info)
                if not success:
                    logger.error(f"[{state.instance_id}] 应用补丁失败: {message}")
                    is_fatal_error = True
                    fatal_error_details = {"result": "PATCH_APPLY_FAILED", "error": message}
                    break  # Stop if patch can't be applied

                test_result = state.env_service.run_execute_test(test_content, "reproduction_test",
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
                logger.error(f"[{state.instance_id}] an exception occurred during test {i + 1}: {e}")
                is_fatal_error = True
                fatal_error_details = {"result": "ERROR", "error": str(e)}
                break
            finally:
                if test_instance_id:
                    self.docker_manager.cleanup_instance(test_instance_id)

        # Aggregate results
        state.passed_tests_count = passed_count
        state.test_stdout = "\n\n".join(all_stdout)
        state.test_stderr = "\n\n".join(all_stderr)

        history_entry = {
            "iteration": state.feedback_iteration,
            "patch": state.patch,
            "passed_tests_count": passed_count,
            "total_tests_count": total_tests,
            "details": per_test_feedback
        }

        if is_fatal_error:
            state.test_result = fatal_error_details["result"]
            state.test_stderr += f"\n\nFATAL ERROR: {fatal_error_details.get('error', 'Unknown')}"
            history_entry["error"] = fatal_error_details.get('error')
        elif passed_count == total_tests:
            state.test_result = "PASSED"
            logger.info(f"[{state.instance_id}] 所有测试通过！ ({passed_count}/{total_tests})")
        else:
            state.test_result = "FAILED"
            logger.info(f"[{state.instance_id}] 测试失败 ({passed_count}/{total_tests} passed)")

        history_entry["result"] = state.test_result
        history_entry["stdout"] = state.test_stdout
        history_entry["stderr"] = state.test_stderr
        state.feedback_history.append(history_entry)

        if state.test_result != "PASSED":
            state.feedback_iteration += 1

        logger.info(f"[{state.instance_id}] 执行节点完成，当前反馈迭代次数: {state.feedback_iteration}")

        return state

    def _build_graph(self) -> StateGraph:
        """构建 langgraph 状态图"""
        workflow = StateGraph(RepairState)

        # 添加节点
        workflow.add_node("repair", self.repair_node)
        workflow.add_node("execute", self.execution_node)

        # 设置入口点
        workflow.set_entry_point("repair")

        # 直接从 repair 节点连接到 execute 节点（因为现在在 repair_node 内部处理补丁生成）
        workflow.add_edge("repair", "execute")

        # 添加条件边：从 execute 节点根据测试结果决定下一步
        workflow.add_conditional_edges(
            "execute",
            self._should_feedback,
            {
                "repair": "repair",
                "end": END
            }
        )

        return workflow.compile()

    async def run(self,
                  instance: Dict[str, Any],
                  output_dir: Path,
                  container_info: Optional[ContainerInfo] = None,
                  env_service: Optional[EnvironmentService] = None,
                  skip_execution: bool = False) -> Dict[str, Any]:
        """运行单个实例的修复流程"""
        # 初始化状态
        initial_state = RepairState(
            instance=instance,
            instance_id=instance["instance_id"],
            repo=instance["repo"],
            problem_statement=instance["problem_statement"],
            reproduction_test=instance["reproduction_test"],
            base_commit=instance["base_commit"],
            container_info=container_info,
            env_service=env_service,
            skip_execution=skip_execution
        )

        # 运行图
        final_state = await self.graph.ainvoke(initial_state, {"recursion_limit": 8192})

        # 保存 messages 到 traj 文件
        traj_file = output_dir / f"{instance['instance_id']}.traj"

        simplified_messages = []
        for msg in final_state["messages"]:
            simplified_msg = {
                "type": msg.type,
                "content": msg.content,
            }
            if hasattr(msg, "tool_calls") and msg.tool_calls:
                simplified_msg["tool_calls"] = msg.tool_calls

            if isinstance(msg, ToolMessage):
                simplified_msg['tool_call_id'] = msg.tool_call_id

            # Add response_metadata for AIMessage
            if hasattr(msg, "response_metadata") and msg.response_metadata:
                simplified_msg["response_metadata"] = msg.response_metadata

            simplified_messages.append(simplified_msg)

        with open(traj_file, "w", encoding="utf-8") as f:
            json.dump(simplified_messages, f, indent=2, ensure_ascii=False)
        logger.info(f"Messages 已保存到 {traj_file}")

        # 从 feedback_history 中选择最佳补丁
        model_patch = final_state.get("patch") or ""
        test_result = final_state.get("test_result")
        test_stdout = final_state.get("test_stdout")
        test_stderr = final_state.get("test_stderr")
        passed_tests_count = final_state.get("passed_tests_count")
        total_tests_count = final_state.get("total_tests_count")

        if final_state.get('feedback_history'):
            # 找到通过最多测试的迭代
            best_iteration = max(final_state['feedback_history'], key=lambda x: x.get('passed_tests_count', 0))

            model_patch = best_iteration.get("patch", "")
            test_result = best_iteration.get("result")
            test_stdout = best_iteration.get("stdout")
            test_stderr = best_iteration.get("stderr")
            passed_tests_count = best_iteration.get("passed_tests_count")
            total_tests_count = best_iteration.get("total_tests_count")

        # 返回结果
        return {
            "instance_id": instance["instance_id"],
            "model_name_or_path": self.model_name,
            "model_patch": model_patch,
            "test_result": test_result,
            "test_stdout": test_stdout,
            "test_stderr": test_stderr,
            "passed_tests_count": passed_tests_count,
            "total_tests_count": total_tests_count,
            "feedback_iteration": final_state.get("feedback_iteration"),
        }


def read_jsonl(file_path: str) -> List[Dict[str, Any]]:
    """读取 JSONL 文件"""
    instances = []
    with open(file_path, "r", encoding="utf-8") as f:
        for line in f:
            if line.strip():
                instances.append(json.loads(line))
    return instances


async def main():
    """主函数"""
    # 解析命令行参数
    parser = argparse.ArgumentParser(description='运行修复 agent')
    parser.add_argument(
        '--instance_ids',
        nargs='+',
        help='指定要处理的 instance id（可以指定多个）',
        default=None
    )
    parser.add_argument(
        '--start',
        type=int,
        help='开始处理的行号（从0开始，包含）',
        default=None
    )
    parser.add_argument(
        '--end',
        type=int,
        help='结束处理的行号（包含）',
        default=None
    )
    parser.add_argument(
        '--skip-execution',
        action='store_true',
        default=False
    )
    args = parser.parse_args()

    logger.warning(args)

    # 读取数据
    data_file = "data/swebench-verified-mixed.jsonl"
    instances = read_jsonl(data_file)

    # 如果指定了 instance_ids，则按 instance_ids 过滤
    if args.instance_ids:
        instances = [inst for inst in instances if inst["instance_id"] in args.instance_ids]
        logger.info(f"按 instance_ids 过滤后得到 {len(instances)} 个实例")
    # 否则如果指定了 start/end，则按行号范围切片
    elif args.start is not None or args.end is not None:
        start = args.start if args.start is not None else 0
        end = args.end if args.end is not None else len(instances) - 1
        instances = instances[start:end + 1]
        logger.info(f"按行号范围 [{start}, {end}] 切片后得到 {len(instances)} 个实例")

    logger.info(f"读取到 {len(instances)} 个实例")

    # 创建 agent
    agent = RepairAgent(model_name="deepseek-v3.2")

    # 初始化 LLM with tools
    await agent.initialize()

    # 结果保存目录
    output_dir = Path("./repair_output")
    output_dir.mkdir(parents=True, exist_ok=True)

    # 运行每个实例
    for i, instance in enumerate(instances):
        instance_id = instance["instance_id"]
        logger.info(f"\n{'=' * 80}")
        logger.info(f"处理实例 {i + 1}/{len(instances)}: {instance_id}")
        logger.info(f"{'=' * 80}")

        # 检查是否已处理
        output_file = output_dir / f"{instance_id}.json"
        if output_file.exists():
            logger.info(f"实例 {instance_id} 已处理，跳过")
            continue

        try:
            # 启动 Docker 容器（使用 instance 作为 swebench_data）
            logger.info(f"[{instance_id}] 启动 Docker 容器")
            container_info = agent.docker_manager.build_and_start_container(
                swebench_data=instance,
                force_rebuild=False,
                run_id="repair_agent",
                copy_from_container=False
            )
            logger.info(f"[{instance_id}] Docker 容器已启动: {container_info.container_name}")

            # 初始化环境服务
            env_service = EnvironmentService()
            env_service.set_docker_mode(container_info, instance)
            env_service.set_base_path(container_info.repo_path_in_container)
            env_service.set_inject_dir(container_info.repo_path_in_container)

            # Step 2: Set container info for tools to use
            set_container_info(container_info)

            # Step 3: Use unique host path for graph construction to avoid concurrent conflicts
            container_working_directory = Path(container_info.working_directory)
            set_dir_name(container_working_directory)

            # 运行修复流程，传递容器信息
            result = await agent.run(instance, output_dir, container_info, env_service, args.skip_execution)

            # 保存结果
            with open(output_file, "w", encoding="utf-8") as f:
                json.dump({
                    "instance_id": result["instance_id"],
                    "model_name_or_path": result["model_name_or_path"],
                    "model_patch": result["model_patch"],
                    "test_result": result.get("test_result"),
                    "passed_tests_count": result.get("passed_tests_count"),
                    "total_tests_count": result.get("total_tests_count"),
                    "feedback_iteration": result.get("feedback_iteration"),
                }, f, indent=2, ensure_ascii=False)

            logger.info(f"实例 {instance_id} 处理完成，结果: {result['test_result']}")

        except Exception as e:
            logger.error(f"处理实例 {instance_id} 时出错: {e}")
            # 保存错误结果
            error_result = {
                "instance_id": instance_id,
                "model_name_or_path": agent.model_name,
                "model_patch": "",
                "test_result": "ERROR",
                "error_message": str(e)
            }
            with open(output_file, "w", encoding="utf-8") as f:
                json.dump(error_result, f, indent=2, ensure_ascii=False)
        finally:
            # 清理 Docker 容器
            try:
                agent.docker_manager.cleanup_instance(instance_id)
            except Exception as e:
                logger.warning(f"清理容器时出错: {e}")

    logger.info("所有实例处理完成！")


if __name__ == "__main__":
    asyncio.run(main())
