import json
import operator
from typing import Dict, List, Annotated, Union, Any

from langchain_core.messages import BaseMessage
from langgraph.graph import StateGraph, START, END
from langgraph.graph.message import add_messages
from typing_extensions import TypedDict

from .bug_localization_agent import BugLocalizationAgent
from .config import initialize_llm_with_tools
from .environment_service import EnvironmentService
from .error_recovery import ErrorRecoveryManager
from .root_cause_analysis_agent import RootCauseAnalysisAgent
from .swtbench.constants import MAP_REPO_TO_TEST_FRAMEWORK, REPO_TO_TEST_DIR_MAP
from .test_generation_hints_agent import TestGenerationHintsAgent

# Generator graph - will be set during initialization
_generator_graph_compiled = None
from .logging_manager import LoggerManager

# 获取全局logger实例
logger = LoggerManager().logger
error_recovery = ErrorRecoveryManager()


class PlannerState(TypedDict):
    env_server: EnvironmentService  # 环境服务
    hints: str  # 生成的测试生成提示
    test_cases: Annotated[List, operator.add]  # 生成的测试用例列表（新结构）
    issue_description: str  # 问题描述
    root_cause: Dict[str, Any]  # 根本原因
    dir_name: str  # 测试用例所在目录
    bug_locations: Dict[str, Any]  # Bug定位结果
    enable_bug_localization: bool  # 是否启用bug定位功能
    enable_root_cause_analysis: bool  # 是否启用原因分析功能
    enable_test_hints_generation: bool  # 是否启用测试提示生成功能
    enable_feedback_iteration: bool  # 是否启用迭代反馈
    # 交互历史（支持 LLM 处理）
    messages: Annotated[List[Union[dict, BaseMessage]], add_messages]
    # Repository and version information
    repo: str
    version: str
    instance: Dict
    test_command: str
    local_repo_path: str


def planner_init_state(state: PlannerState):
    return {
        "messages": [],
        "test_cases": [],
        "temp_test_cases": [],
        "bug_locations": {},
    }


async def bug_localization(state: PlannerState):
    """
    **状态节点**：Bug定位
    使用BugLocalizationAgent定位可能的bug位置
    """
    # 检查是否启用bug定位功能
    enable_bug_localization = state.get("enable_bug_localization", True)

    # 如果未启用bug定位功能，直接返回空的bug_locations
    if not enable_bug_localization:
        logger.warn("Bug localization is disabled, skipping bug localization")
        return {
            "bug_locations": {},
        }

    bug_localization_agent = BugLocalizationAgent()

    # 执行bug定位
    issue_description = state["issue_description"]
    dir_name = state.get("dir_name", "")

    try:
        # 调用BugLocalizationAgent进行bug定位
        localization_result = await bug_localization_agent.localize_bugs(issue_description, dir_name)

        return {
            "bug_locations": localization_result,
        }
    except Exception as e:
        logger.error(f"Error during bug localization: {e}")
        return {
            "bug_locations": {},
        }


async def root_cause_analysis(state: PlannerState):
    enable_root_cause_analysis = state.get("enable_root_cause_analysis", True)

    if not enable_root_cause_analysis:
        logger.warn("Root cause analysis is disabled, skipping root cause analysis")
        return {
            "root_cause": {}
        }

    root_cause_agent = RootCauseAnalysisAgent()

    root_cause = await root_cause_agent.analyze_root_cause(
        state["issue_description"],
        get_suspicious_locations(state.get("bug_locations", {})),
        state.get("dir_name", "")
    )

    return {
        "root_cause": root_cause,
    }


async def test_hints_generation(state: PlannerState):
    enable_test_hints_generation = state.get("enable_test_hints_generation", True)

    if not enable_test_hints_generation:
        logger.warn("Test hints generation is disabled, skipping test hints generation")
        return {
            "hints": ""
        }

    hints_agent = TestGenerationHintsAgent()

    return {
        "hints": await hints_agent.generate_hints(
            state["issue_description"],
            get_suspicious_locations(state.get("bug_locations", {})),
            get_root_cause(state.get("root_cause", {})),
            state["dir_name"]
        )
    }


async def test_generator(state: PlannerState):
    # context_manager.create_context_checkpoint(state, "planner_to_generator_transition")

    # Create state bridge from planner to generator
    # generator_context = create_state_bridge("planner", "generator", state)

    # Compute test_file_path (same logic as in generator.py execution node)
    repo = state.get("repo", "")
    instance_id = state.get("instance", {}).get("instance_id", "")
    test_dir = REPO_TO_TEST_DIR_MAP.get(repo, "tests/")
    test_file_path = f"{test_dir}/test_repro_agent_{instance_id}.py" if test_dir else f"test_repro_agent_{instance_id}.py"

    # Invoke generator with enhanced context, passing test generation hints
    generator_input = {
        "env_server": state["env_server"],
        "hints": get_hints(state.get("hints", "")),  # 传递测试生成提示
        "root_cause": get_root_cause(state.get("root_cause", "")),
        "issue_description": state["issue_description"],
        "dir_name": state["dir_name"],
        "suspicious_locations": get_suspicious_locations(state.get("bug_locations", {})),  # 传递可疑位置信息
        "enable_feedback_iteration": state.get("enable_feedback_iteration", True),
        "repo": repo,
        "version": state.get("version", ""),
        "instance": state.get("instance"),
        "test_command": MAP_REPO_TO_TEST_FRAMEWORK.get(repo, {}).get(state.get("version", ""), ""),
        "test_file_path": test_file_path,
        "local_repo_path": state.get("local_repo_path"),
        # **generator_context  # Include bridged context
    }

    response = await _generator_graph_compiled.ainvoke(generator_input)

    # If the generator graph failed (e.g., by hitting the failure endpoint),
    # it won't produce a test case. We should check for this and return an empty list.
    if not response.get("test_case"):
        logger.error("Test generation failed to produce a test case. No results will be recorded.")
        return {
            "test_cases": []
        }

    # Use new response structure from generator
    test_case_result = {
        "test_case": response.get("test_case", ""),
        "raw_test_output": response.get("raw_test_output", {}),
        "execution_review_result": response.get("execution_review_result", {}),
        "issue_reproduced_successfully": response.get("issue_reproduced_successfully", False),
        "root_cause": response.get("root_cause", state["root_cause"]),
        "hints": response.get("hints", state["hints"]),
        "feedback_times": response.get("feedback_times", 0)
    }

    return {
        "test_cases": [test_case_result]
    }


def test_acceptor(state: PlannerState):
    # context_manager.create_context_checkpoint(state, "test_case_acceptance")

    # Preserve comprehensive context for final output
    final_output = {
        "test_cases": state["test_cases"],
        "root_cause": state["root_cause"],
        "hints": state["hints"],
        "issue_description": state.get("issue_description", ""),
        "dir_name": state.get("dir_name", ""),
        # "total_iterations": len(context_manager.get_transition_history()),
        # "context_summary": context_manager.get_context_summary(state)
    }

    return final_output


def get_suspicious_locations(bug_locations: Dict[str, Any] | None) -> str:
    suspicious_locations = ""
    if bug_locations and bug_locations.get("suspicious_locations"):
        suspicious_locations += "\n\n### Suspicious Locations\n"
        suspicious_locations += json.dumps(bug_locations["suspicious_locations"], indent=2, ensure_ascii=False)

    return suspicious_locations


def get_root_cause(root_cause: Dict[str, Any] | None) -> str:
    if root_cause:
        root_cause = "\n\n### Root Cause Analysis\n" + json.dumps(root_cause, indent=2, ensure_ascii=False)
    else:
        root_cause = ""

    return root_cause


def get_hints(hints: str | None) -> str:
    if hints:
        hints = "\n\n### Test Generation Hints" + hints
    else:
        hints = ""

    return hints


graph_builder = StateGraph(PlannerState)

graph_builder.add_node("initState", planner_init_state)
graph_builder.add_node("bugLocalization", bug_localization)
graph_builder.add_node("rootCauseAnalyzer", root_cause_analysis)
# graph_builder.add_node("contextCompressor", context_compressor)
graph_builder.add_node("testGenerationHintsGenerator", test_hints_generation)
graph_builder.add_node("testGenerator", test_generator)
graph_builder.add_node("testAcceptor", test_acceptor)

graph_builder.add_edge(START, "initState")
graph_builder.add_edge("initState", "bugLocalization")
graph_builder.add_edge("bugLocalization", "rootCauseAnalyzer")
graph_builder.add_edge("rootCauseAnalyzer", "testGenerationHintsGenerator")
graph_builder.add_edge("testGenerationHintsGenerator", "testGenerator")
graph_builder.add_edge("testGenerator", "testAcceptor")
graph_builder.add_edge("testAcceptor", END)

# Initialize graph as None - will be compiled async
graph = None


async def compile_planner_graph():
    """Compile the planner graph with MCP tools"""
    global graph

    # Initialize global llm_with_tools
    await initialize_llm_with_tools()

    # Compile the graph
    graph = graph_builder.compile()

    return graph


def set_generator_graph(generator_graph):
    """Set the generator graph for use in planner"""
    global _generator_graph_compiled
    _generator_graph_compiled = generator_graph
