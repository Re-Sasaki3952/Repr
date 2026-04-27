from typing import Dict, Any, Optional

from langchain_core.messages import ToolMessage, AIMessage, HumanMessage

from .common_tools_executor import execute_tool_calls
from .common_utils import extract_json_from_content
from .config import get_llm_with_tools, llm, MAX_ROOT_CAUSE_ANALYSIS_COUNT
from .conversation_logger import get_conversation_logger, extract_token_info_from_response
from .logging_manager import LoggerManager
from .prompt_template import ROOT_CAUSE_ANALYZER_PROMPT_TEMPLATE
from .stream_handler import stream_llm_call

logger = LoggerManager().logger


class RootCauseAnalysisAgent:
    """Root Cause Analysis Agent for analyzing bug reports and identifying underlying causes"""

    async def analyze_root_cause(
            self,
            issue_description: str,
            suspicious_locations: str = None,
            dir_name: str = None,
            update_progress: Optional[callable] = None
    ) -> Dict[str, Any]:
        """
        Analyze the root cause of a bug based on the problem statement and optional bug locations.
        
        Args:
            issue_description: The bug report or issue description
            suspicious_locations: suspicious locations from bug localization agent
            dir_name: Absolute path of repo
            update_progress: 进度更新函数
            
        Returns:
            Root cause analysis as a structured dictionary
        """
        logger.info("Starting root cause analysis")

        # Initialize conversation logging
        conv_logger = get_conversation_logger()
        conversation_id = None
        if conv_logger:
            conversation_id = conv_logger.start_conversation("root_cause_analysis_agent")

        prompt = ROOT_CAUSE_ANALYZER_PROMPT_TEMPLATE.invoke({
            "issue_description": issue_description,
            "suspicious_locations": suspicious_locations if suspicious_locations else "",
            "dir_name": dir_name
        })
        messages = prompt.to_messages()

        # Log initial prompt messages
        if conv_logger and conversation_id:
            conv_logger.log_messages_batch(
                "root_cause_analysis_agent",
                messages,
                conversation_id,
                metadata={
                    "context": "initial_analysis",
                    "issue_description": issue_description[:200] + "..." if len(
                        issue_description) > 200 else issue_description,
                    "has_bug_locations": bool(suspicious_locations)
                }
            )

        # Get LLM with tools
        llm_with_tools = get_llm_with_tools()

        # Iterative analysis with tool calling
        max_iterations = MAX_ROOT_CAUSE_ANALYSIS_COUNT
        iteration = 0
        result = None

        try:
            while iteration < max_iterations:
                iteration += 1
                logger.info(f"Root cause analysis iteration {iteration}")

                # Call LLM (使用流式调用)
                result = await stream_llm_call(
                    llm_with_tools,
                    messages,
                    task_name=f"Root Cause Analysis Iteration {iteration}"
                )

                # Log LLM response
                if conv_logger and conversation_id:
                    token_info = extract_token_info_from_response(result)
                    conv_logger.log_message(
                        "root_cause_analysis_agent",
                        result,
                        conversation_id,
                        metadata={"iteration": iteration, "stage": "llm_response"},
                        token_info=token_info
                    )

                # Check for tool calls
                if hasattr(result, "tool_calls") and result.tool_calls:
                    # 有工具调用，先添加消息，然后执行工具调用
                    messages.append(result)

                    # Execute tool calls
                    tool_results = await self._execute_tool_calls(result.tool_calls, update_progress)
                    for tool_result in tool_results:
                        messages.append(tool_result)

                        # Log each tool result
                        if conv_logger and conversation_id:
                            conv_logger.log_message(
                                "root_cause_analysis_agent",
                                tool_result,
                                conversation_id,
                                metadata={"iteration": iteration, "stage": "tool_result"}
                            )
                else:
                    # 没有工具调用，尝试解析结果
                    parsed_result = self._parse_root_cause_result(result.content)
                    if not parsed_result:
                        # 解析失败，不添加这条消息，直接继续循环
                        logger.warning(f"Failed to parse root cause result at iteration {iteration}, retrying...")
                        continue
                    # 解析成功，添加消息并退出循环
                    messages.append(result)
                    break

            # 如果达到最大迭代次数且仍有工具调用，强制生成最终结果
            if iteration >= max_iterations and (hasattr(result, "tool_calls") and result.tool_calls):
                logger.warning(
                    f"Root cause analysis reached max iterations ({max_iterations}), forcing final generation")

                force_prompt = (
                    "Based on all the information gathered above, please provide the final root cause analysis "
                    "in the required JSON format without using any tools. Output a valid JSON object with "
                    "root_cause_summary, error_category, execution_path, focal_methods, trigger_conditions, "
                    "test_generation_hints, and confidence_score following the specified schema.")

                if type(messages[-1]) == AIMessage and (
                        hasattr(messages[-1], "tool_calls") and messages[-1].tool_calls):
                    messages.append(ToolMessage(
                        content=force_prompt,
                        name=result.tool_calls[0]["name"],
                        tool_call_id=result.tool_calls[0]["id"]
                    ))
                else:
                    messages.append(HumanMessage(
                        content=force_prompt
                    ))

                # Log forced prompt
                if conv_logger and conversation_id:
                    conv_logger.log_message(
                        "root_cause_analysis_agent",
                        messages[-1],
                        conversation_id,
                        metadata={"stage": "forced_generation", "reason": "max_iterations_reached"}
                    )

                result = await stream_llm_call(
                    llm,
                    messages,
                    task_name="Root Cause Analysis Final Generation"
                )  # 使用基础LLM，不带工具
                messages.append(result)

                # Log forced result
                if conv_logger and conversation_id:
                    conv_logger.log_message(
                        "root_cause_analysis_agent",
                        result,
                        conversation_id,
                        metadata={"stage": "forced_generation_result"}
                    )

                logger.info("Forced generation completed for root cause analysis")

            if result:
                logger.info(f"Root cause analysis result: {result.content}")
                parsed_result = self._parse_root_cause_result(result.content)
                return parsed_result
            else:
                logger.warning("No result generated after all iterations")
                return {}


        except Exception as e:
            logger.error(f"Agent error at iteration {iteration}: {e}")
            raise
        finally:
            # Ensure conversation is saved even if an error occurs
            if conv_logger and conversation_id:
                try:
                    conv_logger.save_conversation("root_cause_analysis_agent", conversation_id)
                except Exception as save_error:
                    logger.error(f"Failed to save conversation: {save_error}")

    async def _execute_tool_calls(self, tool_calls, update_progress=None):
        """
        Execute tool calls from the LLM using the common tools executor.
        
        Args:
            tool_calls: List of tool calls to execute
            update_progress: Optional progress update callback function
            
        Returns:
            List of tool results as ToolMessage objects
        """
        # 使用公共工具执行器执行工具调用
        return await execute_tool_calls(tool_calls, update_progress=update_progress)

    def _parse_root_cause_result(self, content: str) -> Dict[str, Any]:
        """
        Parse the root cause analysis result from LLM response (JSON format).
        
        Args:
            content: LLM response content (should be JSON format)
            
        Returns:
            Parsed root cause analysis as a dictionary
        """
        try:
            # Try to parse JSON format first
            json_data = extract_json_from_content(content)
            if not json_data:
                logger.warning("Could not extract valid JSON from content")
                return {}

            return json_data

        except Exception as e:
            logger.error(f"Error parsing JSON root cause result: {e}")
            return {}
