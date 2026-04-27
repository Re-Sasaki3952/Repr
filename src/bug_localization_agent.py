from typing import Dict, Any, Optional

from langchain_core.messages import ToolMessage, AIMessage, HumanMessage

from .common_tools_executor import execute_tool_calls
from .common_utils import extract_json_from_content
from .config import get_llm_with_tools, llm, MAX_BUG_LOCALIZATION_COUNT
from .conversation_logger import get_conversation_logger, extract_token_info_from_response
from .logging_manager import LoggerManager
from .prompt_template import BUG_LOCALIZATION_PROMPT_TEMPLATE
from .stream_handler import stream_llm_call

logger = LoggerManager().logger


class BugLocalizationAgent:
    """Bug定位Agent，用于从issue描述中定位可能的bug位置"""

    async def localize_bugs(
            self,
            issue_description: str,
            dir_name: str,
            update_progress: Optional[callable] = None
    ) -> Dict[str, Any]:
        """
        使用LLM进行bug定位
        
        Args:
            issue_description: 问题描述
            dir_name: 项目目录路径
            update_progress: 进度更新回调函数

        Returns:
            包含定位结果的字典
        """
        # Initialize conversation logging
        conv_logger = get_conversation_logger()
        conversation_id = None
        if conv_logger:
            conversation_id = conv_logger.start_conversation("bug_localization_agent")

        # 构建prompt
        prompt = BUG_LOCALIZATION_PROMPT_TEMPLATE.invoke({"issue_description": issue_description, "dir_name": dir_name})
        messages = prompt.to_messages()

        # Log initial prompt messages
        if conv_logger and conversation_id:
            conv_logger.log_messages_batch(
                "bug_localization_agent",
                messages,
                conversation_id,
                metadata={
                    "context": "initial_localization",
                    "issue_description": issue_description[:200] + "..." if len(
                        issue_description) > 200 else issue_description,
                    "dir_name": dir_name
                }
            )

        # 获取带工具的LLM实例
        llm_with_tools = get_llm_with_tools()

        # 迭代执行，直到获得最终结果
        max_iterations = MAX_BUG_LOCALIZATION_COUNT
        iteration = 0
        result = None

        try:
            while iteration < max_iterations:
                iteration += 1
                logger.info(f"LLM-based bug localization iteration {iteration}")

                # 调用LLM (使用流式调用)
                result = await stream_llm_call(
                    llm_with_tools,
                    messages,
                    task_name=f"Bug Localization Iteration {iteration}"
                )

                # Log LLM response
                if conv_logger and conversation_id:
                    token_info = extract_token_info_from_response(result)
                    conv_logger.log_message(
                        "bug_localization_agent",
                        result,
                        conversation_id,
                        metadata={"iteration": iteration, "stage": "llm_response"},
                        token_info=token_info
                    )

                # 检查是否有工具调用
                if hasattr(result, "tool_calls") and result.tool_calls:
                    # 有工具调用，先添加消息，然后执行工具调用
                    messages.append(result)

                    tool_results = await self._execute_tool_calls(result.tool_calls, update_progress=update_progress)
                    for tool_result in tool_results:
                        messages.append(tool_result)

                        # Log each tool result
                        if conv_logger and conversation_id:
                            conv_logger.log_message(
                                "bug_localization_agent",
                                tool_result,
                                conversation_id,
                                metadata={"iteration": iteration, "stage": "tool_result"}
                            )
                else:
                    # 没有工具调用，尝试解析结果
                    parsed_result = self._parse_localization_result(result.content)
                    if not parsed_result:
                        # 解析失败，不添加这条消息，直接继续循环
                        logger.warning(f"Failed to parse localization result at iteration {iteration}, retrying...")
                        continue
                    # 解析成功，添加消息并退出循环
                    messages.append(result)
                    break

            # 如果达到最大迭代次数且仍有工具调用，强制生成最终结果
            if iteration >= max_iterations and (hasattr(result, "tool_calls") and result.tool_calls):
                logger.warning(f"Bug localization reached max iterations ({max_iterations}), forcing final generation")

                force_prompt = (
                    "Based on all the information gathered above, please provide the final bug localization result "
                    "in the required JSON format without using any tools. Output a valid JSON object with "
                    "keywords_identified, and suspicious_locations following the specified schema.")

                if isinstance(messages[-1], AIMessage) and (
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
                        "bug_localization_agent",
                        messages[-1],
                        conversation_id,
                        metadata={"stage": "forced_generation", "reason": "max_iterations_reached"}
                    )

                result = await stream_llm_call(
                    llm,
                    messages,
                    task_name="Bug Localization Final Generation"
                )  # 使用基础LLM，不带工具
                messages.append(result)

                # Log forced result
                if conv_logger and conversation_id:
                    conv_logger.log_message(
                        "bug_localization_agent",
                        result,
                        conversation_id,
                        metadata={"stage": "forced_generation_result"}
                    )

                logger.info("Forced generation completed for bug localization")

            if result:
                logger.info(f"Bug Localization result: {result.content}")
                parsed_result = self._parse_localization_result(result.content)
                return parsed_result
            else:
                logger.warning("No result generated after all iterations")
                return {}
        except Exception as e:
            logger.error(f"Bug localization error at iteration {iteration}: {e}")
            raise
        finally:
            # 确保 conversation 被保存，即使发生错误
            if conv_logger and conversation_id:
                try:
                    conv_logger.save_conversation("bug_localization_agent", conversation_id)
                except Exception as save_error:
                    logger.error(f"Failed to save bug localization conversation: {save_error}")

    async def _execute_tool_calls(self, tool_calls, update_progress: Optional[callable] = None):
        """
        执行工具调用
        
        Args:
            tool_calls: 工具调用列表
            update_progress: 可选的进度更新回调函数
            
        Returns:
            工具执行结果列表
        """
        # 使用公共工具执行器执行工具调用
        return await execute_tool_calls(tool_calls, update_progress=update_progress)

    def _parse_localization_result(self, content: str) -> Dict[str, Any]:
        """
        解析LLM的定位结果（新的JSON格式）
        
        Args:
            content: LLM的输出内容（应为JSON格式）
            
        Returns:
            解析后的定位结果字典
        """
        try:
            # 尝试解析JSON格式
            json_data = extract_json_from_content(content)
            if not json_data:
                logger.warning("Could not extract valid JSON from content")
                return {}

            return json_data
        except Exception as e:
            logger.error(f"Error parsing JSON localization result: {e}")
            return {}
