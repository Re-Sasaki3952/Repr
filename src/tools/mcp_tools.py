from ..logging_manager import LoggerManager

logger = LoggerManager().logger

# Initialize MCP client
mcp_client = None
try:
    from langchain_mcp_adapters.client import MultiServerMCPClient

    mcp_client = MultiServerMCPClient(
        {
            "SequentialThinking": {
                "command": "npx",
                "args": [
                    "-y",
                    "@modelcontextprotocol/server-sequential-thinking"
                ],
                "transport": "stdio",
            },
        }
    )
except ImportError:
    logger.warning("langchain_mcp_adapters not available, MCP tools will not work")


# Async function to get MCP tools - will be called by graph builders
async def get_mcp_tools():
    """Get MCP tools asynchronously"""
    try:
        if mcp_client is None:
            logger.warning("MCP client not initialized")
            return []

        logger.info("Getting mcp tools...")
        return await mcp_client.get_tools()
    except Exception as e:
        logger.error(f"Error getting MCP tools: {e}")
        return []
