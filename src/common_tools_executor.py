import json
from typing import List, Dict, Any, Optional

from langchain_core.messages import ToolMessage
from langchain_core.tools import BaseTool

from .config import get_tools_by_name
from .logging_manager import LoggerManager

logger = LoggerManager().logger


class CommonToolsExecutor:
    """公共工具执行器，用于统一执行所有类型工具（包括MCP工具）"""

    def __init__(self):
        # 初始化时获取所有工具并构建名称映射
        self.tools_by_name = self._build_tools_mapping()

    def _build_tools_mapping(self) -> Dict[str, BaseTool]:
        """
        构建工具名称到工具对象的映射
        
        Returns:
            Dict[str, BaseTool]: 工具名称到工具对象的映射
        """
        # 直接从配置中获取工具映射
        tools_mapping = get_tools_by_name()

        if tools_mapping is None:
            logger.warning("No tools mapping available. Returning empty mapping.")
            return {}

        logger.info(f"Built tools mapping with {len(tools_mapping)} tools")
        return tools_mapping

    async def execute_tool_calls(
            self,
            tool_calls: List[Dict[str, Any]],
            tools_by_name: Dict[str, BaseTool] = None,
            update_progress: Optional[callable] = None
    ) -> List[ToolMessage]:
        """
        执行工具调用
        
        Args:
            tool_calls: 工具调用列表
            tools_by_name: 可选的工具映射，如果不提供则使用实例的映射
            update_progress: 可选的进度更新回调函数
            
        Returns:
            List[ToolMessage]: 工具执行结果消息列表
        """
        # 使用提供的工具映射或实例的工具映射
        tools_mapping = tools_by_name if tools_by_name is not None else self.tools_by_name

        # 创建大小写不敏感的映射
        tools_case_insensitive = {name.lower(): tool for name, tool in tools_mapping.items()}

        results = []
        for tool_call in tool_calls:
            tool_name = tool_call["name"]
            tool_args = tool_call["args"]
            tool_call_id = tool_call.get("id", "unknown")

            # 尝试精确匹配
            if tool_name in tools_mapping:
                tool_func = tools_mapping[tool_name]
            # 尝试大小写不敏感匹配
            elif tool_name.lower() in tools_case_insensitive:
                tool_func = tools_case_insensitive[tool_name.lower()]
                logger.info(f"Using case-insensitive match for tool: {tool_name}")
            else:
                logger.warning(f"Unknown tool: {tool_name}")
                results.append(ToolMessage(
                    content=f"Unknown tool: {tool_name}",
                    name=tool_name,
                    tool_call_id=tool_call_id
                ))
                continue

            # 更新进度（如果提供了回调函数）
            if update_progress:
                try:
                    await update_progress(tool_name)
                except Exception as e:
                    logger.warning(f"Error updating progress: {e}")

            try:
                # 检查工具是否是异步的
                if hasattr(tool_func, 'ainvoke'):
                    tool_result = await tool_func.ainvoke(tool_args)
                else:
                    tool_result = tool_func.invoke(tool_args)

                # 序列化结果
                payload = tool_result if isinstance(tool_result, str) else json.dumps(tool_result, default=str)
                results.append(ToolMessage(
                    content=payload,
                    name=tool_name,
                    tool_call_id=tool_call_id
                ))
                logger.info(
                    f"Executing tool: {tool_name} with parameters: {LoggerManager.format_dict(tool_args)} and result: {LoggerManager.format_dict(payload)}")
            except Exception as e:
                logger.error(f"Error executing tool {tool_name}: {e}")
                results.append(ToolMessage(
                    content=f"Error: {str(e)}",
                    name=tool_name,
                    tool_call_id=tool_call_id
                ))

        return results

    def refresh_tools_mapping(self) -> Dict[str, BaseTool]:
        """
        刷新工具映射，重新获取所有可用工具
        
        Returns:
            Dict[str, BaseTool]: 更新后的工具映射
        """
        self.tools_by_name = self._build_tools_mapping()
        return self.tools_by_name


# 创建全局实例
# 修复创建时机问题：使用惰性初始化，只在首次使用时创建
_common_tools_executor = None


def _get_common_tools_executor():
    """获取全局工具执行器实例，采用惰性初始化"""
    global _common_tools_executor
    if _common_tools_executor is None:
        _common_tools_executor = CommonToolsExecutor()
    return _common_tools_executor


def refresh_global_tools_mapping():
    """刷新全局工具映射"""
    global _common_tools_executor
    if _common_tools_executor is not None:
        _common_tools_executor.refresh_tools_mapping()


async def execute_tool_calls(
        tool_calls: List[Dict[str, Any]],
        update_progress: Optional[callable] = None
) -> List[ToolMessage]:
    """
    全局工具执行函数，提供简便的工具执行接口
    
    Args:
        tool_calls: 工具调用列表
        update_progress: 可选的进度更新回调函数
        
    Returns:
        List[ToolMessage]: 工具执行结果消息列表
    """
    executor = _get_common_tools_executor()
    return await executor.execute_tool_calls(tool_calls, update_progress=update_progress)
