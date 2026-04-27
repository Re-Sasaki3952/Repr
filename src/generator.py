import traceback
from typing import TypedDict, List, Annotated, Union, Dict

from langchain_core.messages import HumanMessage, BaseMessage, ToolMessage
from langgraph.constants import START, END
from langgraph.graph import add_messages, StateGraph
from langgraph.types import RetryPolicy

from .common_utils import code_to_patch
from .config import *
from .config import initialize_llm_with_tools
from .environment_service import EnvironmentService
from .error_recovery import (
    ErrorRecoveryManager
)
from .execution_review_agent import ExecutionReviewAgent
from .logging_manager import LoggerManager
from .swtbench.constants import REPO_TO_TEST_DIR_MAP
from .test_generation_agent import TestGenerationAgent

# 获取全局logger实例
logger = LoggerManager().logger
error_recovery = ErrorRecoveryManager()


# 状态定义
class GeneratorState(TypedDict):
    env_server: EnvironmentService  # 环境服务
    feedback_times: int  # 反馈次数
    max_feedback_times: int  # 最大反馈次数
    issue_description: str  # 问题描述
    root_cause: str  # 根本原因
    hints: str  # 建议列表
    suspicious_locations: str  # 可疑位置信息
    test_case: str  # 生成的测试用例
    test_class_name: str  # 测试类名
    dir_name: str  # 测试用例所在目录
    test_generation_count: int  # 测试生成迭代次数
    code_extraction_failure_count: int  # 代码提取失败次数
    # 交互历史（支持 LLM 处理）
    messages: Annotated[List[Union[dict, BaseMessage]], add_messages]
    log_message: list  # 日志消息
    enable_feedback_iteration: bool

    # Raw execution data and review results
    raw_test_output: Dict  # Raw execution data: {status_map, stdout, stderr}
    execution_review_result: Dict  # Result from ExecutionReviewAgent analysis
    issue_reproduced_successfully: bool  # Flag indicating successful bug reproduction

    # Repository and version information
    repo: str
    version: str
    instance: Dict  # SWEbenchInstance data for SWT-bench harness
    test_command: str
    test_file_path: str
    local_repo_path: str


def generator_init_state(state: GeneratorState):
    """
    初始化状态
    注意：保留传入的 instance，不覆盖为 None
    """
    return {
        "messages": [],
        "feedback_times": 0,
        "max_feedback_times": MAX_FEEDBACK_TIMES,
        "log_message": [],
        "test_case": None,
        "test_generation_count": 0,
        "code_extraction_failure_count": 0,
        "raw_test_output": {},
        "execution_review_result": {},
        "issue_reproduced_successfully": False,
    }


def reset_generator_state(state: GeneratorState):
    """
    重置生成器状态，清空messages和相关计数器
    保留核心配置信息（issue_description, hints等）
    """
    logger.warning("Resetting generator state due to repeated failures")

    return {
        # Clear conversation state
        "messages": [],
        "feedback_times": 0,
        "test_generation_count": 0,
        "code_extraction_failure_count": 0,

        # Clear test execution state
        "test_case": None,
        "raw_test_output": {},
        "execution_review_result": {},
        "issue_reproduced_successfully": False,

        # Keep core configuration and context
        "max_feedback_times": state.get("max_feedback_times", MAX_FEEDBACK_TIMES),
        "issue_description": state.get("issue_description", ""),
        "root_cause": state.get("root_cause", ""),
        "hints": state.get("hints", ""),
        "suspicious_locations": state.get("suspicious_locations", ""),
        "dir_name": state.get("dir_name", ""),
        "env_server": state.get("env_server"),
        "log_message": state.get("log_message", []),
        "repo": state.get("repo", ""),
        "version": state.get("version", ""),
        "instance": state.get("instance"),
        "test_command": state.get("test_command", ""),
        "test_file_path": state.get("test_file_path", "")
    }


async def test_generator(state: GeneratorState):
    """
    **状态节点**：测试用例生成
    使用 TestGenerationAgent 生成测试用例
    """
    generation_agent = TestGenerationAgent()

    hints = state.get("hints", "")
    root_cause = state.get("root_cause", "")
    issue_description = state.get("issue_description", "")
    dir_name = state.get("dir_name", "")
    suspicious_locations = state.get("suspicious_locations", "")

    # Check different scenarios for message handling
    feedback_times = state.get("feedback_times", 0)
    code_extraction_failure_count = state.get("code_extraction_failure_count", 0)
    existing_messages = None

    if feedback_times > 0:
        # This is a feedback iteration, use existing conversation messages
        existing_messages = state.get("messages", [])
        logger.info(
            f"Detected feedback iteration {feedback_times}, continuing from existing conversation with {len(existing_messages)} messages")
    elif code_extraction_failure_count > 0:
        # This is a code extraction retry, use existing messages to avoid re-adding prompt template
        existing_messages = state.get("messages", [])
        logger.info(
            f"Detected code extraction retry (failure count: {code_extraction_failure_count}), continuing from existing conversation with {len(existing_messages)} messages")
    else:
        # Initial test generation or post-reset generation (both start fresh)
        logger.info("Initial test generation or post-reset, starting new conversation")

    # Use the agent to generate test case with all hints
    generation_result = await generation_agent.generate_test_case(
        hints,
        root_cause,
        issue_description,
        dir_name,
        suspicious_locations,
        existing_messages=existing_messages,
        repo=state.get("repo", ""),
        version=state.get("version", ""),
        test_command=state.get("test_command", ""),
        test_file_path=state.get("test_file_path", ""),
    )

    # Extract results
    test_case = generation_result["test_case"]
    updated_messages = generation_result["updated_messages"]

    # Return the generated test case and updated conversation state
    return {
        "test_case": test_case,
        "messages": updated_messages,  # Update state with new conversation messages
        "test_generation_count": state.get("test_generation_count", 0) + 1
    }


async def code_extractor(state: GeneratorState):
    """
    **状态节点**：代码提取
    从状态中提取由 TestGenerationAgent 生成的测试用例
    """
    test_case = state.get("test_case", None)
    current_failure_count = state.get("code_extraction_failure_count", 0)

    if not test_case:
        # Increment failure count when test case extraction fails
        new_failure_count = current_failure_count + 1
        logger.warning(f"Code extraction failed (attempt {new_failure_count}): No test case was generated")

        messages = state.get("messages", [])
        last_message = None if not messages else messages[-1]
        failed_prompt = f"I can not extract test case from your response (attempt {new_failure_count}). Please ensure the test case code is wrapped in a markdown code block, for example:\n```python\n# Your test code here\n```\n"
        # 如果 AiMessage 有 tool_calls，这里得返回一个 ToolMessage
        if last_message and hasattr(last_message, "tool_calls") and last_message.tool_calls:
            messages.append(ToolMessage(
                content=failed_prompt,
                name=last_message.tool_calls[0]["name"],
                tool_call_id=last_message.tool_calls[0]["id"],
            ))
        else:
            messages.append(HumanMessage(failed_prompt))
        return {
            "messages": messages,
            "test_case": None,
            "code_extraction_failure_count": new_failure_count
        }

    # Reset failure count on successful extraction
    logger.info("Code extraction successful, resetting failure count")
    return {
        "test_case": test_case,
        "test_class_name": "reproduce_test",
        "code_extraction_failure_count": 0
    }


async def extract_checker(state: GeneratorState):
    """
    **分支判断**
    根据'代码提取'节点的输出结果，判断下一步的执行路径
    如果无法提取代码或代码缺少信息，则返回'测试用例生成'节点
    否则进入'执行'节点

    增加了防死循环机制：如果连续失败超过10次，直接失败结束
    """
    test_case = state["test_case"]
    failure_count = state.get("code_extraction_failure_count", 0)

    if test_case:
        logger.info("Code extraction successful, proceeding to execution")
        return "execution"

    # Check if we've exceeded the maximum failure threshold
    MAX_CODE_EXTRACTION_FAILURES = 10
    if failure_count >= MAX_CODE_EXTRACTION_FAILURES:
        logger.error(f"Code extraction failed {failure_count} times, ending graph execution.")
        return "failure"
    else:
        logger.warning(
            f"Code extraction failed (attempt {failure_count}/{MAX_CODE_EXTRACTION_FAILURES}), continuing to testGenerator")
        return "testGenerator"


async def execution(state: GeneratorState):
    """
    **状态节点**：执行
    Execute test via SWT-bench harness and save raw output data
    """
    test_case = state.get("test_case", "")
    env_server = state.get("env_server")

    if not test_case:
        logger.error("No test case to execute")
        raw_output = {
            "stdout": "",
            "stderr": "No test case provided for execution",
            "status_map": {}
        }
        return {
            "raw_test_output": raw_output
        }

    try:
        # Convert test_case (complete file content) to git diff format
        # Use test_file_path from state (computed in planner.py)
        file_path = state.get("test_file_path", "")
        if not file_path:
            # Fallback: compute from instance info
            instance = state.get("instance") or {}
            instance_id = instance.get("instance_id", "unknown")
            repo = instance.get("repo", "")
            test_dir = REPO_TO_TEST_DIR_MAP.get(repo, "tests/")
            file_path = f"{test_dir}/test_repro_agent_{instance_id}.py" if test_dir else f"test_repro_agent_{instance_id}.py"
        test_patch = code_to_patch(
            file_path=file_path,
            content=test_case,
            is_new=True
        )

        # Execute via SWT-bench harness
        harness_result = env_server.execute_test_via_harness(
            instance=state.get("instance") or {},
            prediction_patch=test_patch,
            run_id=f"repro_agent_gen_{state.get('feedback_times', 0)}",
            timeout=300,
            local_repo_path=state.get("local_repo_path"),
        )

        # Extract raw output from harness result
        raw_output = {
            "stdout": harness_result["raw_output"],
            "stderr": "",
            "status_map": harness_result["status_map"],
        }

        logger.info(f"Test execution completed via SWT-bench harness")
        return {
            "raw_test_output": raw_output
        }

    except Exception as e:
        tb_str = traceback.format_exc()
        logger.error(f"Test execution failed: {e}\nStack trace:\n{tb_str}")
        raw_output = {
            "stdout": "",
            "stderr": f"Execution failed: {str(e)}\nStack trace:\n{tb_str}",
            "status_map": {}
        }
        return {
            "raw_test_output": raw_output
        }


async def execution_review(state: GeneratorState):
    """
    **状态节点**：执行结果审查
    使用ExecutionReviewAgent分析测试执行结果，判断是否成功复现问题
    """
    raw_output = state.get("raw_test_output", {})
    status_map = raw_output.get("status_map", {})
    stdout = raw_output.get("stdout", "")
    stderr = raw_output.get("stderr", "")

    # 如果没有开启迭代反馈功能，则直接返回 issue_reproduced_successfully: true
    if not state.get("enable_feedback_iteration", True):
        logger.warn("Feedback iteration is disabled, skipping feedback iteration")
        return {
            "execution_review_result": {
                "issue_reproduced_successfully": True,
                "confidence_score": 1.0,
                "reasoning": "Disable feedback iteration, skip execution review",
                "feedback_summary": "Disable feedback iteration, skip execution review",
                "recommended_action": "report_success"
            },
            "issue_reproduced_successfully": True
        }

    # Get context information for analysis
    issue_description = state.get("issue_description", "")
    root_cause = state.get("root_cause", "")
    hints = state.get("hints", "")
    suspicious_locations = state.get("suspicious_locations", "")
    test_case = state.get("test_case", "")

    logger.info(f"Starting execution review for status_map: {status_map}")

    # Create and use ExecutionReviewAgent
    review_agent = ExecutionReviewAgent()

    try:
        review_result = await review_agent.review_execution(
            status_map=status_map,
            stdout=stdout,
            stderr=stderr,
            issue_description=issue_description,
            root_cause=root_cause,
            hints=hints,
            suspicious_locations=suspicious_locations,
            test_case=test_case,
            dir_name=state.get("dir_name", ""),
        )

        logger.info(f"Execution review completed: {review_result}")

        return {
            "execution_review_result": review_result,
            "issue_reproduced_successfully": review_result.get("issue_reproduced_successfully", False)
        }

    except Exception as e:
        logger.error(f"Execution review failed: {e}")
        # Conservative fallback - assume test needs regeneration
        fallback_result = {
            "issue_reproduced_successfully": False,
            "confidence_score": 0.0,
            "reasoning": f"Execution review failed: {str(e)}. Defaulting to test regeneration.",
            "feedback_summary": f"Execution review failed - regenerate test due to analysis error",
            "recommended_action": "regenerate_test"
        }
        return {
            "execution_review_result": fallback_result,
            "issue_reproduced_successfully": False
        }


async def execution_review_checker(state: GeneratorState):
    """
    **分支判断**
    根据执行审查结果决定下一步路径
    """
    issue_reproduced = state.get("issue_reproduced_successfully", False)

    if issue_reproduced:
        logger.info("Execution review determined bug was successfully reproduced - proceeding to report generation")
        return "reportGenerator"
    else:
        logger.info("Execution review determined test needs improvement - entering feedback iteration")
        return "feedbackIteration"


async def feedback_iteration(state: GeneratorState):
    """
    **状态节点**：反馈迭代
    基于执行审查的结果提供具体的测试改进指导
    """
    logger.info("====== FEEDBACK ITERATION NODE STARTED ======")

    # Get raw execution data and review results
    raw_output = state.get("raw_test_output", {})
    status_map = raw_output.get("status_map", {})
    stdout = raw_output.get("stdout", "")
    stderr = raw_output.get("stderr", "")
    review_result = state.get("execution_review_result", {})

    feedback_times = state["feedback_times"] + 1
    max_feedback_times = state["max_feedback_times"]

    logger.info(f"Feedback iteration details: feedback_times={feedback_times}, max_feedback_times={max_feedback_times}")
    logger.info(f"Test execution details: status_map={status_map}, stdout_len={len(stdout)}, stderr_len={len(stderr)}")

    # Determine test outcome from status_map
    # status_map: {test_name: "PASSED" | "FAILED" | "ERROR" | "SKIPPED"}
    if not status_map:
        # Empty status_map means system error (no tests could run)
        test_outcome = "system_error"
    elif all(v in ("PASSED", "SKIPPED") for v in status_map.values()):
        # All tests passed or skipped - bug NOT reproduced
        test_outcome = "passed"
    elif any(v in ("FAILED", "ERROR") for v in status_map.values()):
        # Some tests failed or errored - bug reproduced (but may not be target issue)
        test_outcome = "failed"
    else:
        test_outcome = "unknown"

    # Check if maximum feedback iterations reached
    if feedback_times >= max_feedback_times:
        logger.info("Maximum feedback iterations reached - preparing final report")
        combined_output = f"STDOUT:\n{stdout}\n\nSTDERR:\n{stderr}\n\nStatus Map: {status_map}"
        result = {
            "feedback_times": feedback_times,
            "messages": [HumanMessage(
                f"Maximum feedback iterations reached. Moving to final report generation.\n\n"
                f"Final test execution details:\n{combined_output}"
            )]
        }
        logger.info("====== FEEDBACK ITERATION NODE COMPLETED (MAX REACHED) ======")
        return result

    # reasoning from execution_review_agent is already the complete feedback message
    logger.info(f"Generating feedback message for test_outcome={test_outcome}")
    feedback_message = review_result.get("reasoning", "")

    if not feedback_message:
        # Fallback if reasoning is somehow empty
        logger.warning("Empty reasoning from execution_review_agent, using fallback")
        combined_output = f"STDOUT:\n{stdout}\n\nSTDERR:\n{stderr}\n\nStatus Map: {status_map}"
        feedback_message = (
            f"Ran into an unexpected situation — no reasoning available from execution review. "
            f"Please review the test, issue description, and execution output below.\n\n"
            f"Execution output:\n{combined_output}"
        )

    logger.info(f"Generated feedback message: {feedback_message}")
    result = {
        "feedback_times": feedback_times,
        "test_generation_count": 0,
        "messages": [HumanMessage(feedback_message)]
    }
    logger.info("====== FEEDBACK ITERATION NODE COMPLETED ======")
    return result


async def feedback_iteration_checker(state: GeneratorState):
    """
    **分支判断**
    根据反馈迭代结果决定下一步路径
    """
    feedback_times = state.get("feedback_times", 0)
    max_feedback_times = state.get("max_feedback_times", MAX_FEEDBACK_TIMES)

    logger.info("====== FEEDBACK ITERATION CHECKER ======")
    logger.info(
        f"Checking feedback iteration status: feedback_times={feedback_times}, max_feedback_times={max_feedback_times}")

    if feedback_times < max_feedback_times:
        logger.info(
            f"Continuing feedback iterations - proceeding to testGenerator (iteration {feedback_times}/{max_feedback_times})")
        return "testGenerator"
    else:
        logger.info(f"Maximum feedback iterations reached - proceeding to reportGenerator")
        return "reportGenerator"


async def report_generator(state: GeneratorState):
    """
    **状态节点**：报告生成
    生成阶段结束，进入报告生成阶段，返回测试用例
    使用新的测试执行方式和结果格式，不保留向后兼容性
    """
    # context_manager.create_context_checkpoint(state, "final_report_generation")

    # Get raw execution data and review results
    raw_output = state.get("raw_test_output", {})
    execution_review_result = state.get("execution_review_result", {})

    # Create final context with new structure only
    final_context = {
        "test_case": state["test_case"],
        "raw_test_output": raw_output,
        "execution_review_result": execution_review_result,
        "issue_reproduced_successfully": state.get("issue_reproduced_successfully", False),
        "root_cause": state.get("root_cause", ""),
        "issue_description": state.get("issue_description", ""),
        "hints": state.get("hints", ""),
        "feedback_times": state.get("feedback_times", 0),
    }

    return final_context


##########################################################################
############################## 进行状态图的构建 #############################
##########################################################################


generator_graph = StateGraph(GeneratorState)

generator_graph.add_node("init", generator_init_state)
generator_graph.add_node("testGenerator", test_generator,
                         retry_policy=RetryPolicy(max_attempts=3, retry_on=ValueError))
generator_graph.add_node("codeExtractor", code_extractor)
generator_graph.add_node("execution", execution)
generator_graph.add_node("executionReview", execution_review)
generator_graph.add_node("feedbackIteration", feedback_iteration)
generator_graph.add_node("reportGenerator", report_generator)

generator_graph.add_edge(START, "init")
generator_graph.add_edge("init", "testGenerator")
generator_graph.add_edge("testGenerator", "codeExtractor")
generator_graph.add_conditional_edges(
    "codeExtractor", extract_checker,
    {
        "testGenerator": "testGenerator",
        "failure": END,
        "execution": "execution"
    }
)
generator_graph.add_edge("execution", "executionReview")
generator_graph.add_conditional_edges(
    "executionReview",
    execution_review_checker,
    {
        "feedbackIteration": "feedbackIteration",
        "reportGenerator": "reportGenerator"
    }
)
generator_graph.add_conditional_edges(
    "feedbackIteration",
    feedback_iteration_checker,
    {
        "testGenerator": "testGenerator",
        "reportGenerator": "reportGenerator"
    }
)
# generator_graph.add_conditional_edges(
#     "contextCompressor", compression_checker,
#     {
#         "compress": "contextCompressor",  # Re-compress if needed
#         "continue": "testGenerator"  # Continue to next iteration
#     }
# )
generator_graph.add_edge("reportGenerator", END)

# Initialize graph as None - will be compiled async
generator_graph_compiled = None


async def compile_generator_graph():
    """Compile the generator graph with MCP tools"""
    global generator_graph_compiled

    # Initialize global llm_with_tools
    await initialize_llm_with_tools()

    # Compile the graph
    generator_graph_compiled = generator_graph.compile()

    return generator_graph_compiled
