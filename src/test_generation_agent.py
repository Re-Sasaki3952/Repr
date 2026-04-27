from typing import Dict, Optional

from langchain_core.messages import ToolMessage, AIMessage, HumanMessage

from .common_tools_executor import execute_tool_calls
from .common_utils import extract_code
from .config import get_llm_with_tools, llm, MAX_TEST_GENERATION_COUNT
from .conversation_logger import get_conversation_logger, extract_token_info_from_response
from .logging_manager import LoggerManager
from .prompt_template import TEST_GENERATOR_PROMPT_TEMPLATE
from .stream_handler import stream_llm_call

logger = LoggerManager().logger


class TestGenerationAgent:
    """Test Case Generation Agent for creating executable test code from suggestions"""

    async def generate_test_case(
            self,
            hints: str | None,
            root_cause: str | None,
            issue_description: str,
            dir_name: str,
            suspicious_locations: str | None,
            existing_messages: Optional[list] = None,
            update_progress: Optional[callable] = None,
            repo: str = None,
            version: str = None,
            test_command: str = None,
            test_file_path: str = None,
    ) -> Dict:
        """
        Generate a test case based on test generation hints and context information.
        
        Args:
            hints: Test generation hints from TestGenerationHintsAgent
            root_cause: Root cause analysis from RootCauseAnalysisAgent
            issue_description: Original bug report
            dir_name: Project directory path
            suspicious_locations: Bug localization information
            existing_messages: Optional list of existing conversation messages to continue from
            update_progress: 进度更新函数
            repo: 仓库名
            version: 仓库版本
            test_command: 测试命令
            test_file_path: 测试文件路径
            
        Returns:
            Dict containing "test_case" (str or None) and "updated_messages" (list)
        """
        # Initialize conversation logging
        conv_logger = get_conversation_logger()
        conversation_id = None

        # Check if we should continue from existing messages (feedback iteration)
        if existing_messages:
            logger.info(
                f"Continuing test case generation from existing conversation with {len(existing_messages)} messages")
            messages = existing_messages.copy()

            # Log existing messages if we have conversation logger
            if conv_logger:
                conversation_id = conv_logger.start_conversation("test_generation_agent", "feedback_iteration")
                conv_logger.log_messages_batch(
                    "test_generation_agent",
                    existing_messages,
                    conversation_id,
                    metadata={"context": "feedback_iteration", "existing_messages_count": len(existing_messages)}
                )
        else:
            logger.info(f"Starting new test case generation with test generation hints")

            # Build the prompt with all context information
            prompt_information = {
                "issue_description": issue_description,
                "suspicious_locations": suspicious_locations if suspicious_locations else "",
                "root_cause": root_cause if root_cause else "",
                "hints": hints if hints else "",
                "dir_name": dir_name,
                "repo": repo or "",
                "version": version or "",
                "test_command": test_command or "",
                "test_file_path": test_file_path or "",
            }

            prompt = TEST_GENERATOR_PROMPT_TEMPLATE.invoke(prompt_information)
            messages = prompt.to_messages()

            # Start conversation logging for new generation
            if conv_logger:
                conversation_id = conv_logger.start_conversation("test_generation_agent", "initial_generation")
                conv_logger.log_messages_batch(
                    "test_generation_agent",
                    messages,
                    conversation_id,
                    metadata={
                        "context": "initial_generation",
                        "hints": hints[:200] + "..." if len(hints) > 200 else hints,
                        "issue_description": issue_description[:200] + "..." if len(
                            issue_description) > 200 else issue_description
                    }
                )

        # Get LLM with tools
        llm_with_tools = get_llm_with_tools()

        # Iterative generation with tool calling
        max_iterations = MAX_TEST_GENERATION_COUNT  # MAX_TEST_GENERATION_COUNT
        iteration = 0
        result = None

        try:
            while iteration < max_iterations:
                iteration += 1
                logger.info(f"Test case generation iteration {iteration}")

                # Call LLM (使用流式调用)
                result = await stream_llm_call(
                    llm_with_tools,
                    messages,
                    task_name=f"Test Generation Iteration {iteration}"
                )

                # Log LLM response
                if conv_logger and conversation_id:
                    token_info = extract_token_info_from_response(result)
                    conv_logger.log_message(
                        "test_generation_agent",
                        result,
                        conversation_id,
                        metadata={"iteration": iteration, "stage": "llm_response"},
                        token_info=token_info
                    )

                # Check for tool calls
                if hasattr(result, 'tool_calls') and result.tool_calls:
                    # 有工具调用，先添加消息，然后执行工具调用
                    messages.append(result)

                    # Execute tool calls
                    tool_results = await self._execute_tool_calls(result.tool_calls, update_progress)
                    for tool_result in tool_results:
                        messages.append(tool_result)

                        # Log each tool result
                        if conv_logger and conversation_id:
                            conv_logger.log_message(
                                "test_generation_agent",
                                tool_result,
                                conversation_id,
                                metadata={"iteration": iteration, "stage": "tool_result"}
                            )
                else:
                    # 没有工具调用，尝试解析结果
                    test_case = self._extract_test_case(result.content)
                    if not test_case:
                        # 解析失败，不添加这条消息，直接继续循环
                        logger.warning(f"Failed to extract test case at iteration {iteration}, retrying...")
                        continue
                    # 解析成功，添加消息并退出循环
                    messages.append(result)
                    break

            # 如果达到最大迭代次数且仍有工具调用，强制生成最终结果
            if iteration >= max_iterations and (hasattr(result, 'tool_calls') and result.tool_calls):
                logger.warning(
                    f"Test case generation reached max iterations ({max_iterations}), forcing final generation")

                force_prompt = ("Based on all the information gathered above, please provide the final test case code "
                                "without using any tools. Generate executable test code that reproduces the described issue.")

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
                        "test_generation_agent",
                        messages[-1],
                        conversation_id,
                        metadata={"stage": "forced_generation", "reason": "max_iterations_reached"}
                    )

                result = await stream_llm_call(
                    llm,
                    messages,
                    task_name="Test Generation Final Generation"
                )  # 使用基础LLM，不带工具
                messages.append(result)

                # Log forced result
                if conv_logger and conversation_id:
                    conv_logger.log_message(
                        "test_generation_agent",
                        result,
                        conversation_id,
                        metadata={"stage": "forced_generation_result"}
                    )

                logger.info("Forced generation completed for test case generation")

            # Extract test case
            test_case = self._extract_test_case(result.content)
            logger.info("Test case generation completed")
            # Return both test case and updated messages for state persistence
            return {
                "test_case": test_case,
                "updated_messages": messages
            }
        except Exception as e:
            logger.error(f"Agent error at iteration {iteration}: {e}")
            raise
        finally:
            # Ensure conversation is saved even if an error occurs
            if conv_logger and conversation_id:
                try:
                    conv_logger.save_conversation("test_generation_agent", conversation_id)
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

    def _extract_test_case(self, content: str) -> Optional[str]:
        """
        Extract the test case from the LLM response.
        
        Args:
            content: LLM response content
            
        Returns:
            Extracted test case code or None if not found
        """
        return extract_code(content)
