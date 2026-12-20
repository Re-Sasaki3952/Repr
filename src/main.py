import argparse
import asyncio
import csv
import json
import logging
import traceback
from pathlib import Path
from typing import Dict, Any, List

from tqdm import tqdm

from .common_utils import add_record, add_test_case, code_to_patch
from .config import *
from .conversation_logger import initialize_conversation_logger
from .docker_container_manager import get_docker_manager, ContainerStartupTimeout
from .environment_service import EnvironmentService
from .generator import compile_generator_graph
from .graph_retriever import GraphRetriever
from .knowledge_graph import construct_tags
from .knowledge_graph.storage_manager import get_storage_manager
from .logging_manager import LoggerManager
from .planner import PlannerState, compile_planner_graph, set_generator_graph
from .swtbench.constants import REPO_TO_TEST_DIR_MAP
from .swtbench.docker_build import BuildImageError
from .tools import set_dir_name, set_container_info
from .tools.graph_tool import GRAPH_RETRIEVER

config = {
    "recursion_limit": RECURSION_LIMIT,
    # Token tracking callback for precise usage monitoring and compression
    # "callbacks": [get_global_token_tracker()]
}
graph_retriever = GraphRetriever()
############### log setting ###############
logger_manager = LoggerManager()
logger = logger_manager.logger

# instance to skip due to image build error
INSTANCE_TO_SKIP = [
    "astropy__astropy-6938",
    "astropy__astropy-7746"
]


def get_local_repo_path(repo: str) -> str | None:
    # build_dir 的相对路径, see docker_build.py
    # 不能够 outside docker context
    # Use pre-cloned repos only when REPRO_LOCAL_REPO_DIR is set (the original
    # setup used /root/zy). Otherwise return None so the image build clones the
    # repo from GitHub, as the official SWT-bench harness does.
    local_repo_dir = os.environ.get("REPRO_LOCAL_REPO_DIR")
    if not local_repo_dir:
        return None
    return os.path.join(local_repo_dir, repo.split("/")[-1])


def calculate_transition_metrics(before_result: str, after_result: str) -> Dict[str, bool]:
    """
    计算测试结果转换的布尔指标

    Args:
        before_result: patch前的测试结果
        after_result: patch后的测试结果

    Returns:
        包含fail_to_pass, fail_to_fail, pass_to_pass等指标的字典
    """
    return {
        "fail_to_pass": (before_result == "Issue Reproduced" and after_result == "Issue Resolved"),
        "fail_to_fail": (before_result == "Issue Reproduced" and after_result == "Issue Reproduced"),
        "pass_to_pass": (before_result == "Issue Resolved" and after_result == "Issue Resolved")
    }


def save_csv_row_immediately(csv_row: Dict[str, Any], csv_filename: str = "summary_results.csv") -> None:
    """
    立即将CSV行写入到指定的CSV文件中
    """
    csv_output_path = os.path.join("outputs", csv_filename)
    os.makedirs(os.path.dirname(csv_output_path), exist_ok=True)

    fieldnames = ["instance_id", "test_case_index", "test_result_before_patch",
                  "test_result_after_patch", "fail_to_pass", "fail_to_fail", "pass_to_pass", "test_case"]

    try:
        # 检查文件是否存在以决定是否写入header
        file_exists = os.path.exists(csv_output_path)

        with open(csv_output_path, "a", newline="", encoding="utf-8") as csvfile:
            writer = csv.DictWriter(csvfile, fieldnames=fieldnames)

            # 如果文件不存在，写入header
            if not file_exists:
                writer.writeheader()

            writer.writerow(csv_row)

        logger.debug(f"CSV row saved immediately: {csv_row['instance_id']}-{csv_row['test_case_index']}")
    except Exception as e:
        logger.error(f"❌ Failed to save CSV row immediately: {e}")


def save_csv_row_as_json(csv_row: Dict[str, Any], log_dir: str, test_case_index: int) -> None:
    """
    将CSV行数据保存为JSON文件

    Args:
        csv_row: 包含测试结果数据的字典
        log_dir: 日志目录路径
        test_case_index: 测试用例索引
    """
    try:
        # 确保日志目录存在
        json_dir = os.path.join(log_dir, "json_results")
        os.makedirs(json_dir, exist_ok=True)

        # 生成JSON文件名
        json_filename = f"test_case_{test_case_index}_result.json"
        json_filepath = os.path.join(json_dir, json_filename)

        # 保存为JSON文件，缩进格式化以便阅读
        with open(json_filepath, "w", encoding="utf-8") as json_file:
            json.dump(csv_row, json_file, indent=2, ensure_ascii=False)

        logger.info(f"✅ JSON result saved to {json_filepath}")

    except Exception as e:
        logger.error(f"❌ Failed to save JSON result for test case {test_case_index}: {e}")


def construct_graph(host_repo_path: str | Path,
                    instance_id: str,
                    force_rebuild: bool = False,
                    container_repo_path: str = "/testbed") -> None:
    try:
        logger.info("Starting knowledge graph construction process")
        logger.info(f"Processing directory: {host_repo_path}")

        # Step 1: Construct tags from source code
        logger.info("✅ Step 1: Constructing Tags...")
        construct_tags.run(instance_id=instance_id, dir_name=host_repo_path, force=force_rebuild,
                           container_repo_path=container_repo_path)
        logger.info("✅ Step 1 completed: Tags constructed successfully")

        logger.info("🎉 Knowledge graph construction completed successfully!")


    except Exception as e:
        logger.error(f"Error during knowledge graph construction: {e}")
        raise


async def main(
        dataset_name: str = "princeton-nlp/SWE-bench_Lite",
        filter_swt: bool = True,
        dataset_type: str = "lite",
        instance_ids: List[str] = None,
        repos: List[str] = None,
        start: int = 0,
        end: int = None,
        force_rebuild: bool = False,
        csv_filename: str = "summary_results.csv",
        enable_bug_localization: bool = True,
        enable_root_cause_analysis: bool = True,
        enable_test_hints_generation: bool = True,
        enable_feedback_iteration: bool = True
):
    logger.info(
        f"Agent Components\n"
        f"=============================================\n"
        f"enable_bug_localization {enable_bug_localization}\n" +
        f"enable_root_cause_analysis {enable_root_cause_analysis}\n" +
        f"enable_test_hints_generation {enable_test_hints_generation}\n" +
        f"enable_feedback_iteration {enable_feedback_iteration}\n" +
        f"============================================="
    )

    # Import swt_bench dataset loader
    from .swtbench.dataset import load_swebench_dataset

    try:
        swebench_data = load_swebench_dataset(
            name=dataset_name,
            filter_swt=filter_swt,
        )
        logger.info(f"Loaded {len(swebench_data)} instances from dataset")
    except Exception as e:
        logger.error(f"Failed to load dataset: {e}")
        raise

    # 如果提供了 repos，则过滤数据
    if repos:
        filtered_swebench_data = [data for data in swebench_data if data["repo"] in repos]
        logger.info(f"Filtered to {len(filtered_swebench_data)} instances based on provided repos")
        swebench_data = filtered_swebench_data
    else:
        logger.info(f"Processing all {len(swebench_data)} instances")

    # 如果提供了 instance_ids，则过滤数据
    if instance_ids:
        filtered_swebench_data = [data for data in swebench_data if data["instance_id"] in instance_ids]
        logger.info(f"Filtered to {len(filtered_swebench_data)} instances based on provided instance ids")
        swebench_data = filtered_swebench_data
    else:
        logger.info(f"Processing all {len(swebench_data)} instances")

    # Apply start/end range filtering
    if start != 0 or end is not None:
        # Validate parameters
        if start < 0:
            raise ValueError(f"Start index must be >= 0, got {start}")
        if end is not None and end < start:
            raise ValueError(f"End index ({end}) must be >= start index ({start})")
        if end is not None and end > len(swebench_data):
            logger.warning(f"End index {end} exceeds data length {len(swebench_data)}, using last index")
            end = len(swebench_data)

        # Apply range filtering
        if end is not None:
            filtered_swebench_data = swebench_data[start:end + 1]  # +1 to include end index
            logger.info(f"Filtered to {len(filtered_swebench_data)} instances from index {start} to {end} (inclusive)")
        else:
            filtered_swebench_data = swebench_data[start:]
            logger.info(f"Filtered to {len(filtered_swebench_data)} instances starting from index {start}")
        swebench_data = filtered_swebench_data

    # Initialize Docker container manager
    docker_manager = get_docker_manager()
    logger.info("Docker container manager initialized")

    # Compile graphs with MCP tools
    logger.info("Compiling planner and generator graphs with MCP tools...")
    planner_graph = await compile_planner_graph()
    generator_graph = await compile_generator_graph()

    # Set the generator graph in planner so it can use it
    set_generator_graph(generator_graph)

    # 刷新工具映射以确保MCP工具已正确加载
    from .common_tools_executor import refresh_global_tools_mapping
    refresh_global_tools_mapping()
    logger.info("Tools mapping refreshed after graph compilation")

    logger.info("Graphs compiled successfully")

    try:
        for data in tqdm(swebench_data, desc="Generating reproduction test...", total=len(swebench_data)):
            issue_description = data["problem_statement"]
            # Ground truth for verify failed-to-pass
            patch = data["golden_code_patch"]
            instance_id = data["instance_id"]

            if instance_id in INSTANCE_TO_SKIP:
                logger.warning(f"Skipping instance {instance_id} because it failed to build image.")
                continue

            log_dir = f"outputs/{instance_id}"
            if os.path.exists(log_dir):
                continue

            try:
                # Step 1: Build and start Docker container (via SWT-bench harness)
                logger.info(f"🐳 Starting Docker container for {instance_id}")
                container_info = docker_manager.build_and_start_container_swt(
                    instance=data,
                    force_rebuild=force_rebuild,
                    run_id="agent_run",
                    local_repo_path=get_local_repo_path(data["repo"])
                )
                logger.info(f"✅ Container started: {container_info.container_name}")

                # Step 2: Set container info for tools to use
                set_container_info(container_info)

                # Step 3: Use unique host path for graph construction to avoid concurrent conflicts
                container_working_directory = Path(container_info.working_directory)
                host_repo_path = Path(container_info.host_repo_path)
                set_dir_name(container_working_directory)

                # Step 4: Construct knowledge graph from copied repo with container path for replacement
                construct_graph(host_repo_path, instance_id, container_repo_path=container_info.repo_path_in_container)

                # Step 4.5: Load the knowledge graph into GRAPH_RETRIEVER for tools to use
                output_dir = Path(__file__).resolve().parent.parent / "outputs" / instance_id
                GRAPH_RETRIEVER.load(instance_id, str(output_dir))

                # Step 4.6: Clean up kg.msgpack and tags.msgpack after loading into memory
                try:
                    storage_manager = get_storage_manager()
                    kg_file = storage_manager.get_structure_file_path(output_dir / "kg")
                    tags_file = storage_manager.get_tags_file_path(output_dir / "tags")
                    if kg_file.exists():
                        kg_file.unlink()
                    if tags_file.exists():
                        tags_file.unlink()
                except Exception as e:
                    logger.warning(f"Failed to clean up kg/tags files: {e}")

                # Step 5: Clean up copied repo from host to save disk space
                try:
                    docker_manager.cleanup_host_repo(container_info.host_repo_path)
                except Exception as e:
                    logger.warning(f"Failed to cleanup host repo {container_info.host_repo_path}: {e}")

                if not os.path.exists(f"{log_dir}/detail/"):
                    os.makedirs(f"{log_dir}/detail/")

                log_path = f"{log_dir}/detail/{instance_id}.log"
                logger_manager.change_log_path(log_path)

                # Initialize conversation logger for this instance
                conv_logger = initialize_conversation_logger(instance_id, "outputs")
                logger.info(f"Conversation logger initialized for instance {instance_id}")

                # Step 6: Initialize EnvironmentService with Docker mode
                env_server = EnvironmentService()
                env_server.set_docker_mode(container_info, data)  # Enable Docker mode with swebench data
                # Note: base_path and inject_dir are now managed by container
                env_server.set_base_path(container_info.repo_path_in_container)
                env_server.set_inject_dir(container_info.repo_path_in_container)

                state = PlannerState(
                    env_server=env_server,
                    issue_description=issue_description,
                    dir_name=container_working_directory,
                    enable_bug_localization=enable_bug_localization,
                    enable_root_cause_analysis=enable_root_cause_analysis,
                    enable_test_hints_generation=enable_test_hints_generation,
                    enable_feedback_iteration=enable_feedback_iteration,
                    repo=data["repo"],
                    version=data["version"],
                    instance=data,
                    local_repo_path=get_local_repo_path(data["repo"]),
                )

                # Run the planner graph
                async for event in planner_graph.astream(state, config, subgraphs=True):
                    graph_name = str(event[0])

                    local_log_path = f"{log_dir}/detail/{graph_name}.log"
                    local_handler = logging.FileHandler(local_log_path, mode="a")
                    logger_manager.add_file_handler(local_handler)
                    logger_manager.remove_file_handler(local_handler)
                    event = event[1]
                    endpoint = "testAcceptor"
                    if endpoint in event.keys():
                        logger.info("===================== TEST GENERATE END =====================\n\n")
                        test_cases = event[endpoint].get("test_cases", [])

                        if not test_cases:
                            logger.warning(
                                f"No test cases were generated for instance {instance_id}. Skipping patch application and result recording.")
                            docker_manager.cleanup_instance(instance_id)
                        else:
                            root_cause = event[endpoint]["root_cause"]
                            hints = event[endpoint]["hints"]
                            test_case_results = []

                            inner_index = 0
                            for test_case in test_cases:
                                inner_index += 1
                                logger.info(
                                    f"===================== Test Report {inner_index} =====================\n")
                                logger.info(f"test case: {LoggerManager.format_dict(test_case['test_case'])}\n")

                                # Extract execution details from new structure
                                raw_output = test_case.get("raw_test_output", {})
                                review_result = test_case.get("execution_review_result", {})
                                issue_reproduced = test_case.get("issue_reproduced_successfully", False)

                                logger.info(f"raw execution output: {LoggerManager.format_dict(raw_output)}\n")
                                logger.info(
                                    f"execution review result: {LoggerManager.format_dict(review_result)}\n")
                                logger.info(f"issue reproduced successfully: {issue_reproduced}\n")

                                test_case_results.append(test_case)

                            # Use new structure for storage
                            add_record(log_dir, instance_id, test_case_results, root_cause, hints)
                            add_test_case(log_dir, instance_id, test_case_results, root_cause, hints)

                            # 实现patch应用和测试重新执行
                            logger.info("===================== PATCH APPLICATION PHASE =====================")

                            # 收集测试前的结果
                            test_results_before_patch = []
                            for test_case in test_cases:
                                # Use new structure: direct issue_reproduced_successfully flag
                                raw_output = test_case.get("raw_test_output", {})
                                status_map = raw_output.get("status_map", {})
                                issue_reproduced = test_case.get("issue_reproduced_successfully", False)
                                review_result = test_case.get("execution_review_result", {})

                                # Add debugging information for result parsing
                                logger.info(
                                    f"DEBUG: Parsing test result - status_map={status_map}, issue_reproduced={issue_reproduced}")
                                logger.info(
                                    f"DEBUG: Review confidence={review_result.get('confidence_score', 'Unknown')}")

                                # Use direct flag from ExecutionReviewAgent analysis
                                if issue_reproduced:
                                    parsed_result = "Issue Reproduced"
                                    logger.info(
                                        f"DEBUG: Result set to 'Issue Reproduced' based on issue_reproduced_successfully=True")
                                elif not status_map or all(v in ("PASSED", "SKIPPED") for v in status_map.values()):
                                    parsed_result = "Issue Resolved"
                                    logger.info(
                                        f"DEBUG: Result set to 'Issue Resolved' based on status_map (all passed/skipped)")
                                elif any(v in ("FAILED", "ERROR") for v in status_map.values()):
                                    parsed_result = "Test Failed - Other Issues"
                                    logger.info(
                                        f"DEBUG: Result set to 'Test Failed - Other Issues' based on status_map (has failed/error)")
                                else:
                                    parsed_result = "Unknown Error"
                                    logger.info(
                                        f"DEBUG: Result set to 'Unknown Error' - status_map={status_map} didn't match any condition")

                                test_results_before_patch.append(parsed_result)
                                logger.info(f"Test result before patch: {parsed_result}")
                                logger.info(f"  Status map: {status_map}")
                                logger.info(f"  STDOUT: {raw_output.get('stdout', 'N/A')[:3000]}...")
                                logger.info(f"  STDERR: {raw_output.get('stderr', 'N/A')[:3000]}...")

                            # 应用patch并重新执行测试 (via SWT-bench harness)
                            logger.info("Re-executing tests after patch application via SWT-bench harness...")

                            test_results_after_patch = []
                            re_executed_test_cases = []
                            test_dir = REPO_TO_TEST_DIR_MAP.get(data["repo"], "tests/")
                            file_path = f"{test_dir}/test_repro_agent_{instance_id}.py" if test_dir else f"test_repro_agent_{instance_id}.py"
                            try:
                                for i, test_case in enumerate(test_cases):
                                    test_code_content = test_case["test_case"]

                                    # Convert test code to git diff format
                                    test_patch = code_to_patch(
                                        file_path=file_path,
                                        content=test_code_content,
                                        is_new=True
                                    )

                                    logger.info(f"Re-executing test case {i + 1} via SWT-bench harness...")
                                    harness_result = env_server.apply_patch_via_harness(
                                        instance=data,
                                        golden_patch=patch,
                                        test_patch=test_patch,
                                        run_id=f"post_{instance_id}_{i}",
                                        timeout=300,
                                        local_repo_path=get_local_repo_path(data["repo"])
                                    )
                                    logger.info(f"Completed test case {i + 1} execution via harness")

                                    status_map_after = harness_result.get("status_map", {})
                                    stdout_after = harness_result.get("raw_output", "")[:200]

                                    if not status_map_after or all(
                                            v in ("PASSED", "SKIPPED") for v in status_map_after.values()):
                                        parsed_result_after = "Issue Resolved"
                                    elif any(v in ("FAILED", "ERROR") for v in status_map_after.values()):
                                        parsed_result_after = "Issue Reproduced"
                                    else:
                                        parsed_result_after = "Unknown Error"

                                    logger.info(f"  Post-patch Status map: {status_map_after}")
                                    logger.info(f"  Post-patch STDOUT: {stdout_after}...")

                                    test_results_after_patch.append(parsed_result_after)
                                    re_executed_test_cases.append(test_case)
                                    logger.info(f"Test case {i + 1} result after patch: {parsed_result_after}")

                                # 计算转换指标
                                for i, (before, after, test_case) in enumerate(
                                        zip(test_results_before_patch, test_results_after_patch,
                                            re_executed_test_cases)):
                                    metrics = calculate_transition_metrics(before, after)

                                    # 收集CSV数据
                                    csv_row = {
                                        "instance_id": instance_id,
                                        "test_case_index": i,
                                        "test_result_before_patch": before,
                                        "test_result_after_patch": after,
                                        "fail_to_pass": metrics["fail_to_pass"],
                                        "fail_to_fail": metrics["fail_to_fail"],
                                        "pass_to_pass": metrics["pass_to_pass"],
                                        "test_case": code_to_patch(file_path=file_path, content=test_case['test_case'], is_new=True)
                                    }
                                    # 立即保存到CSV文件
                                    save_csv_row_immediately(csv_row, csv_filename)

                                    # 保存为JSON文件
                                    save_csv_row_as_json(csv_row, log_dir, i)

                                    logger.info(f"Test case {i + 1} transition: {before} → {after}")
                                    logger.info(f"Metrics: fail_to_pass={metrics['fail_to_pass']}, "
                                                f"fail_to_fail={metrics['fail_to_fail']}, "
                                                f"pass_to_pass={metrics['pass_to_pass']}")

                            except Exception as e:
                                logger.error(f"Error during patch application or test re-execution: {e}")
                                # 即使失败也要记录数据
                                for i, before in enumerate(test_results_before_patch):
                                    test_case_content = test_cases[i]['test_case']
                                    csv_row = {
                                        "instance_id": instance_id,
                                        "test_case_index": i,
                                        "test_result_before_patch": before,
                                        "test_result_after_patch": "Error",
                                        "fail_to_pass": False,
                                        "fail_to_fail": False,
                                        "pass_to_pass": False,
                                        "test_case": code_to_patch(file_path=file_path, content=test_case_content, is_new=True)
                                    }
                                    # 立即保存到CSV文件
                                    save_csv_row_immediately(csv_row, csv_filename)

                                    # 保存为JSON文件
                                    save_csv_row_as_json(csv_row, log_dir, i)

                            # Clean up container for this instance
                            docker_manager.cleanup_instance(instance_id)

                # Ensure all conversations for this instance are saved
                # conv_logger.save_all_conversations()
                logger.info(f"All conversations saved for instance {instance_id}")

            except ContainerStartupTimeout as e:
                # Container startup timed out - skip this instance and continue
                logger.warning(f"⏰ Container startup timeout for {instance_id}: {e}. Skipping to next instance.")
                docker_manager.cleanup_instance(instance_id)
                continue

            except BuildImageError as e:
                # Docker image build failed - skip this instance and continue
                logger.warning(f"🐳 Docker image build failed for {instance_id}: {e}. Skipping to next instance.")
                docker_manager.cleanup_instance(instance_id)
                continue

            except Exception as e:
                tb_str = traceback.format_exc()
                logger.error(f"Failed to process instance {instance_id}: {type(e).__name__}: {e}\nTraceback:\n{tb_str}")
                # Clean up and continue to next instance
                docker_manager.cleanup_instance(instance_id)
                continue

    finally:
        # Final cleanup
        docker_manager.cleanup_all()
        logger.info("All Docker containers cleaned up")


if __name__ == "__main__":
    # 设置命令行参数解析
    parser = argparse.ArgumentParser(description="SWE-Bench Test Reproduction Tool")
    parser.add_argument(
        "--dataset-name",
        default="princeton-nlp/SWE-bench_Lite",
        help="HuggingFace dataset name (e.g., princeton-nlp/SWE-bench_Lite, princeton-nlp/SWE-bench_Verified)"
    )
    parser.add_argument(
        "--filter-swt",
        action="store_true",
        default=True,
        help="Exclude instances in filter file (SWT-Subset behavior)"
    )
    parser.add_argument(
        "--dataset-type",
        choices=["lite", "verified", "full"],
        default="lite",
        help="Dataset type for filter file selection"
    )
    parser.add_argument(
        "--instance-ids",
        nargs="*",  # 接受0个或多个值
        help="Specific instance IDs to process (if not provided, process all)"
    )
    parser.add_argument(
        "--repos",
        nargs="*",  # 接受0个或多个值
        help="Specific repos to process (if not provided, process all)"
    )
    parser.add_argument(
        "--start",
        type=int,
        default=0,
        help="Start index for processing records (default: 0)"
    )
    parser.add_argument(
        "--end",
        type=int,
        help="End index for processing records (inclusive)"
    )
    parser.add_argument(
        "--force-rebuild",
        action="store_true",
        help="Force rebuild Docker images"
    )
    parser.add_argument(
        "--csv-filename",
        type=str,
        default="summary_results.csv",
        help="CSV output filename (default: summary_results.csv)"
    )
    parser.add_argument(
        "--disable-bug-localization",
        action="store_false",
        dest="enable_bug_localization",
        help="Disable bug localization feature"
    )
    parser.add_argument(
        "--disable-root-cause-analysis",
        action="store_false",
        dest="enable_root_cause_analysis",
        help="Disable root cause analysis feature"
    )
    parser.add_argument(
        "--disable-test-hints-generation",
        action="store_false",
        dest="enable_test_hints_generation",
        help="Disable test hints generation feature"
    )
    parser.add_argument(
        "--disable-feedback-iteration",
        action="store_false",
        dest="enable_feedback_iteration",
        help="Disable feedback iteration feature"
    )

    args = parser.parse_args()

    logger.warning(args)

    # 运行主函数
    asyncio.run(main(
        dataset_name=args.dataset_name,
        filter_swt=args.filter_swt,
        dataset_type=args.dataset_type,
        instance_ids=args.instance_ids,
        repos=args.repos,
        start=args.start,
        end=args.end,
        force_rebuild=args.force_rebuild,
        csv_filename=args.csv_filename,
        enable_bug_localization=args.enable_bug_localization,
        enable_root_cause_analysis=args.enable_root_cause_analysis,
        enable_test_hints_generation=args.enable_test_hints_generation,
        enable_feedback_iteration=args.enable_feedback_iteration
    ))
