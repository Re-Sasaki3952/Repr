import os

from langchain_openai import ChatOpenAI

# Agent 最大递归次数
RECURSION_LIMIT = 1024

# os.environ["OPENAI_API_BASE"] = ""
# os.environ["OPENAI_API_KEY"] = ""
llm = ChatOpenAI(
    # gpt-5-mini (used in the paper) was shut down on 2026-12-11.
    # model="gpt-5-mini",
    model="gpt-5.4-mini",
    # gpt-5-mini defaulted to reasoning effort "medium"; gpt-5.4-mini defaults to "none".
    # Set it explicitly to match the paper's setting. REPRO_REASONING_EFFORT overrides it
    # (the replication also ran with "none"; see replication/REPRODUCE.md).
    reasoning_effort=os.environ.get("REPRO_REASONING_EFFORT") or "medium",
    # gpt-5.4-mini rejects function tools with reasoning_effort on /v1/chat/completions,
    # so use the Responses API (src/stream_handler.py flattens its list content to text).
    use_responses_api=True,
    # Don't keep responses on OpenAI's side (Chat Completions' default; Responses defaults to storing).
    store=False,
    # model="gpt-4o-2024-08-06",
    # max_tokens=32768,
    # temperature=0,
    # temperature for qwen3-coder
    # temperature=0.7,
    # temperature for deepseek-v3.1
    # temperature=1.0,
    # temperature for glm-4.6
    # temperature=1.0,
    # top_p for qwen3-coder
    # top_p=0.8,
    # top_p for deepseek-v3.1 and glm-4.6
    # top_p=0.95,
    max_retries=10,
    timeout=1800
)

# 迭代次数限制配置
MAX_BUG_LOCALIZATION_COUNT = 50  # 缺陷定位的最大迭代次数
MAX_ROOT_CAUSE_ANALYSIS_COUNT = 50  # 根本原因分析最大迭代次数
MAX_TEST_HINTS_GENERATION_COUNT = 50  # 测试用例建议生成最大迭代次数
MAX_TEST_GENERATION_COUNT = 50  # 测试用例生成最大迭代次数
MAX_FEEDBACK_TIMES = 20  # 反馈迭代最大次数

# 上下文压缩配置
MAX_CONTEXT_TOKENS = 256000  # 触发压缩的token阈值 (240k tokens, 留出16k缓冲)
ENABLE_CONTEXT_COMPRESSION = True  # 是否启用上下文压缩功能

# 流式调用配置
ENABLE_STREAMING = True  # 是否启用流式调用

# 流式调用重试配置
STREAMING_RETRY_MAX_ATTEMPTS = 5  # 最大重试次数
STREAMING_RETRY_INITIAL_DELAY = 1.0  # 初始重试延迟（秒）
STREAMING_RETRY_MAX_DELAY = 30.0  # 最大重试延迟（秒）
STREAMING_RETRY_BACKOFF_FACTOR = 2.0  # 指数退避因子

# 知识图谱存储配置
STORAGE_BACKEND = 'msgpack'  # 存储后端类型: 'json' 或 'msgpack'
# 可选值:
# - 'json': 传统JSON格式，最大兼容性
# - 'msgpack': MessagePack格式，更小的文件大小，更快的读写速度

# 全局工具绑定的LLM实例
llm_with_tools = None
all_tools_global = None
tools_by_name_global = {}


async def initialize_llm_with_tools():
    """Initialize global llm_with_tools with all available tools"""
    global llm_with_tools, all_tools_global, tools_by_name_global

    if llm_with_tools is not None:
        return llm_with_tools

    # Import tools here to avoid circular imports
    from .tools import (
        find_related_entities,
        search_files_smart,
        bash,
        read_file,
        interactive_python,
        grep,
        glob,
        get_mcp_tools
    )

    # Base tools
    base_tools = [
        # find_methods_by_name,
        find_related_entities,
        # FIXME: 这个返回结果过多，会造成 LLM 输入的快速膨胀
        # analyze_file_structure,
        # get_class_constructor,
        # find_variable_by_name,
        # get_class_field_variables,
        # extract_import_statements,
        search_files_smart,
        # pip_list,
        # FIXME: 用 read_file 就够了
        # read_many_files,
        interactive_python,
        read_file,
        grep,
        glob,
        bash
    ]

    # Get MCP tools asynchronously
    mcp_tools = await get_mcp_tools()

    # Combine all tools
    all_tools = base_tools + mcp_tools

    # Save all tools globally for access in call_tool functions
    all_tools_global = all_tools

    # Create tools by name mapping for easy access
    tools_by_name_global = {}
    for tool in all_tools:
        if hasattr(tool, 'name') and tool.name:
            tools_by_name_global[tool.name] = tool
        elif hasattr(tool, '__name__') and tool.__name__:
            tools_by_name_global[tool.__name__] = tool
        else:
            # Fallback: use string representation
            tool_name = str(tool)
            tools_by_name_global[tool_name] = tool

    # Bind tools to LLM
    llm_with_tools = llm.bind_tools(all_tools)

    return llm_with_tools


def get_llm():
    return llm


def get_llm_with_tools():
    """Get the global llm_with_tools instance"""
    return llm_with_tools


def get_all_tools():
    """Get the global all_tools_global list"""
    return all_tools_global


def get_tools_by_name():
    """Get the global tools_by_name_global mapping"""
    return tools_by_name_global
