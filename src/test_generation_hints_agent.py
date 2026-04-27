import re
from typing import Optional

from langchain_core.messages import ToolMessage, AIMessage, HumanMessage

from .common_tools_executor import execute_tool_calls
from .config import get_llm_with_tools, llm, MAX_TEST_HINTS_GENERATION_COUNT
from .conversation_logger import get_conversation_logger, extract_token_info_from_response
from .logging_manager import LoggerManager
from .prompt_template import TEST_GENERATION_HINTS_PROMPT_TEMPLATE
from .stream_handler import stream_llm_call

logger = LoggerManager().logger


class TestGenerationHintsAgent:
    """Test Generation Hints Agent for generating focused test reproduction guidance based on root cause analysis"""

    async def generate_hints(
            self,
            issue_description: str,
            suspicious_locations: str | None,
            root_cause: str | None,
            dir_name: str = None,
            update_progress: Optional[callable] = None
    ) -> str:
        """
        Generate test generation hints based on root cause analysis.
        
        Args:
            issue_description: Issue Description
            suspicious_locations: 可疑位置
            root_cause: Root cause analysis from RootCauseAnalysisAgent
            dir_name: Absolute path of repo
            update_progress: 进度更新函数
            
        Returns:
            String containing test generation instruction
        """
        # Initialize conversation logging
        conv_logger = get_conversation_logger()
        conversation_id = None
        if conv_logger:
            conversation_id = conv_logger.start_conversation("test_generation_hints_agent")

        # 构建prompt
        prompt = TEST_GENERATION_HINTS_PROMPT_TEMPLATE.invoke({
            "issue_description": issue_description,
            "suspicious_locations": suspicious_locations if suspicious_locations else "",
            "root_cause": root_cause if root_cause else "",
            "dir_name": dir_name
        })
        messages = prompt.to_messages()

        # Log initial prompt
        if conv_logger and conversation_id:
            conv_logger.log_messages_batch(
                "test_generation_hints_agent",
                messages,
                conversation_id,
                metadata={
                    "context": "hints_generation",
                    "root_cause": str(root_cause)[:300] + "..." if len(str(root_cause)) > 300 else str(root_cause)
                }
            )

        # 获取带工具的LLM实例
        llm_with_tools = get_llm_with_tools()

        # 迭代执行，直到获得最终结果
        max_iterations = MAX_TEST_HINTS_GENERATION_COUNT
        iteration = 0
        result = None

        try:
            while iteration < max_iterations:
                iteration += 1
                logger.info(f"Test generation hints iteration {iteration}")

                # 调用LLM
                result = await stream_llm_call(
                    llm_with_tools,
                    messages,
                    task_name=f"Test Hints Generation Iteration {iteration}"
                )

                # Log LLM response
                if conv_logger and conversation_id:
                    token_info = extract_token_info_from_response(result)
                    conv_logger.log_message(
                        "test_generation_hints_agent",
                        result,
                        conversation_id,
                        metadata={"iteration": iteration, "stage": "llm_response"},
                        token_info=token_info
                    )

                # 检查是否有工具调用
                if hasattr(result, "tool_calls") and result.tool_calls:
                    # 有工具调用，先添加消息，然后执行工具调用
                    messages.append(result)

                    # 执行工具调用
                    tool_results = await self._execute_tool_calls(result.tool_calls, update_progress)
                    for tool_result in tool_results:
                        messages.append(tool_result)

                        # Log each tool result
                        if conv_logger and conversation_id:
                            conv_logger.log_message(
                                "test_generation_hints_agent",
                                tool_result,
                                conversation_id,
                                metadata={"iteration": iteration, "stage": "tool_result"}
                            )
                else:
                    # 没有工具调用，尝试解析结果
                    hints = self._extract_hints(result.content)
                    if not hints:
                        # 解析失败，不添加这条消息，直接继续循环
                        logger.warning(f"Failed to extract hints at iteration {iteration}, retrying...")
                        continue
                    # 解析成功，添加消息并退出循环
                    messages.append(result)
                    break

            # 如果达到最大迭代次数且仍有工具调用，强制生成最终结果
            if iteration >= max_iterations and (hasattr(result, "tool_calls") and result.tool_calls):
                logger.warning(
                    f"Test generation hints reached max iterations ({max_iterations}), forcing final generation")

                force_prompt = (
                    "Based on all the information gathered above, please provide the final test generation hints "
                    "in the required format without using any tools. Output the instruction in triple backticks "
                    "as a single, clear paragraph that describes how to create a test that reproduces the bug.")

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
                        "test_generation_hints_agent",
                        messages[-1],
                        conversation_id,
                        metadata={"stage": "forced_generation", "reason": "max_iterations_reached"}
                    )

                result = await stream_llm_call(
                    llm,
                    messages,
                    task_name="Test Hints Generation Final Generation"
                )  # 使用基础LLM，不带工具
                messages.append(result)

                # Log forced result
                if conv_logger and conversation_id:
                    conv_logger.log_message(
                        "test_generation_hints_agent",
                        result,
                        conversation_id,
                        metadata={"stage": "forced_generation_result"}
                    )

                logger.info("Forced generation completed for test generation hints")

            # 处理结果
            if result:
                logger.info(f"Test Generation Hints result: {result.content}")
                # 最终提取结果
                hints = self._extract_hints(result.content)

                # Log final extraction
                logger.info(f"Final extracted hints: {hints[:100]}..." if hints and len(hints) > 100 else f"Final extracted hints: {hints}")

                return hints if hints else ""
            else:
                logger.warning("No result generated after all iterations")
                return ""

        except Exception as e:
            logger.error(f"Agent error at iteration {iteration}: {e}")
            raise
        finally:
            # Ensure conversation is saved even if an error occurs
            if conv_logger and conversation_id:
                try:
                    conv_logger.save_conversation("test_generation_hints_agent", conversation_id)
                except Exception as save_error:
                    logger.error(f"Failed to save conversation: {save_error}")

    async def _execute_tool_calls(self, tool_calls, update_progress=None):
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

    @staticmethod
    def _extract_hints(text: str) -> str | None:
        """
        Extract test generation instruction from LLM response.
        
        Args:
            text: LLM response text
            
        Returns:
            String instruction or None if not found
        """
        # Look for content within triple backticks (not specifically json)
        fences = re.findall(r"```(?:.*?)?\s*(.*?)```", text, re.DOTALL | re.IGNORECASE)
        for block in fences:
            block = block.strip()
            # Check if it's a meaningful instruction (not empty, not just placeholder text)
            if block and len(block) > 20 and not block.startswith("{"):
                return block
        return None
