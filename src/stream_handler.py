"""
流式响应处理器模块
提供统一的流式LLM调用和响应处理功能
"""
import asyncio
import time
from typing import List, Dict, Any, Optional

from langchain_core.messages import BaseMessage, AIMessage, AIMessageChunk
from langchain_core.runnables import Runnable

from .config import ENABLE_STREAMING, STREAMING_RETRY_MAX_ATTEMPTS, STREAMING_RETRY_INITIAL_DELAY, \
    STREAMING_RETRY_MAX_DELAY, STREAMING_RETRY_BACKOFF_FACTOR
from .logging_manager import LoggerManager

logger = LoggerManager().logger


class StreamResponseHandler:
    """流式响应处理器"""

    def __init__(self, enable_logging: bool = False):
        self.enable_logging = enable_logging
        self.start_time = None
        self.chunk_count = 0
        self.total_tokens = 0

    async def stream_llm_response(
            self,
            llm: Runnable,
            messages: List[BaseMessage],
            extra_body: Optional[Dict[str, Any]] = None,
            on_chunk_callback: Optional[callable] = None
    ) -> AIMessage:
        """
        执行流式LLM调用并聚合响应，带指数退避重试机制

        Args:
            llm: LangChain LLM实例
            messages: 消息列表
            extra_body: 额外的请求参数
            on_chunk_callback: 可选的chunk处理回调函数

        Returns:
            聚合后的AIMessage响应
        """
        if not ENABLE_STREAMING:
            # 回退到非流式调用
            return await self._fallback_to_sync(llm, messages, extra_body)

        # 指数退避重试
        last_exception = None
        for attempt in range(1, STREAMING_RETRY_MAX_ATTEMPTS + 1):
            try:
                return await self._stream_with_aggregation(
                    llm, messages, extra_body, on_chunk_callback
                )
            except Exception as e:
                last_exception = e
                if attempt < STREAMING_RETRY_MAX_ATTEMPTS:
                    # 计算延迟时间: initial_delay * (backoff_factor ^ (attempt - 1))
                    delay = min(
                        STREAMING_RETRY_INITIAL_DELAY * (STREAMING_RETRY_BACKOFF_FACTOR ** (attempt - 1)),
                        STREAMING_RETRY_MAX_DELAY
                    )
                    logger.warning(
                        f"Streaming attempt {attempt}/{STREAMING_RETRY_MAX_ATTEMPTS} failed: {e}. "
                        f"Retrying in {delay:.1f}s..."
                    )
                    await asyncio.sleep(delay)
                else:
                    logger.error(
                        f"All {STREAMING_RETRY_MAX_ATTEMPTS} streaming attempts failed. "
                        f"Last error: {e}. Falling back to sync call."
                    )

        # 所有重试都失败，回退到同步调用
        return await self._fallback_to_sync(llm, messages, extra_body)

    async def _stream_with_aggregation(
            self,
            llm: Runnable,
            messages: List[BaseMessage],
            extra_body: Optional[Dict[str, Any]] = None,
            on_chunk_callback: Optional[callable] = None
    ) -> AIMessage:
        """执行流式调用并聚合结果"""
        self.start_time = time.time()
        self.chunk_count = 0

        chunks = []
        gathered_message = None

        if self.enable_logging:
            logger.info(f"Starting streaming LLM call with {len(messages)} messages")

        try:
            # 创建流式调用
            stream_kwargs = {}
            if extra_body:
                stream_kwargs["extra_body"] = extra_body

            last_chunk = None
            async for chunk in llm.astream(messages, **stream_kwargs):
                self.chunk_count += 1
                chunks.append(chunk)
                last_chunk = chunk

                # 累积消息（包含content和tool_calls）
                if gathered_message is None:
                    gathered_message = chunk
                else:
                    gathered_message = gathered_message + chunk

                # 执行回调函数
                if on_chunk_callback:
                    try:
                        await on_chunk_callback(chunk, gathered_message.content if gathered_message else "")
                    except Exception as callback_error:
                        logger.warning(f"Chunk callback error: {callback_error}")

            # 直接返回累积的消息
            if gathered_message is None:
                # 如果没有收到任何chunk，返回空的AIMessage
                gathered_message = AIMessage(content="", tool_calls=[])

            # 关键修复：从最后一个chunk提取response_metadata（包含token_usage）
            if last_chunk is not None:
                last_chunk_metadata = getattr(last_chunk, 'response_metadata', {})
                if last_chunk_metadata:
                    # 将最后一个chunk的metadata（包含token_usage）附加到最终消息
                    existing_metadata = getattr(gathered_message, 'response_metadata', {})
                    if existing_metadata:
                        existing_metadata.update(last_chunk_metadata)
                    else:
                        gathered_message.response_metadata = last_chunk_metadata

            if self.enable_logging:
                duration = time.time() - self.start_time
                content_len = len(gathered_message.content) if gathered_message.content else 0
                logger.info(
                    f"Streaming completed: {self.chunk_count} chunks, "
                    f"{content_len} chars, {duration:.2f}s"
                )

            return gathered_message

        except asyncio.TimeoutError:
            logger.error("Streaming timeout error")
            raise
        except Exception as e:
            logger.error(f"Streaming error: {e}")
            raise

    async def _fallback_to_sync(
            self,
            llm: Runnable,
            messages: List[BaseMessage],
            extra_body: Optional[Dict[str, Any]] = None
    ) -> AIMessage:
        """回退到同步调用"""
        if self.enable_logging:
            logger.info("Using fallback sync LLM call")

        kwargs = {}
        if extra_body:
            kwargs["extra_body"] = extra_body

        result = await llm.ainvoke(messages, **kwargs)

        if result is None:
            raise RuntimeError("Fallback sync call returned None")

        return result

    def get_stats(self) -> Dict[str, Any]:
        """获取流式调用统计信息"""
        duration = time.time() - self.start_time if self.start_time else 0
        return {
            "chunk_count": self.chunk_count,
            "duration_seconds": duration,
            "chunks_per_second": self.chunk_count / duration if duration > 0 else 0
        }


class StreamingProgress:
    """流式调用进度跟踪器"""

    def __init__(self, task_name: str = "LLM Call"):
        self.task_name = task_name
        self.start_time = None
        self.last_update = None
        self.chunk_count = 0
        self.content_length = 0

    async def on_chunk_received(self, chunk: AIMessageChunk, accumulated_content: str):
        """处理接收到的chunk"""
        current_time = time.time()

        if self.start_time is None:
            self.start_time = current_time
            logger.info(f"🔄 {self.task_name}: Starting streaming response...")

        self.chunk_count += 1
        self.content_length = len(accumulated_content)

        # 每隔一定时间输出进度
        if (self.last_update is None or
                current_time - self.last_update >= 2.0):  # 每2秒更新一次

            duration = current_time - self.start_time
            rate = self.chunk_count / duration if duration > 0 else 0

            logger.info(
                f"📊 {self.task_name}: {self.chunk_count} chunks, "
                f"{self.content_length} chars, {rate:.1f} chunks/s"
            )

            self.last_update = current_time

    def finish(self):
        """完成进度跟踪"""
        if self.start_time:
            duration = time.time() - self.start_time
            logger.info(
                f"✅ {self.task_name}: Completed in {duration:.2f}s, "
                f"{self.chunk_count} chunks, {self.content_length} chars"
            )


# 便捷函数
async def stream_llm_call(
        llm: Runnable,
        messages: List[BaseMessage],
        extra_body: Optional[Dict[str, Any]] = None,
        task_name: str = "LLM Call",
        enable_progress: bool = False
) -> AIMessage:
    """
    便捷的流式LLM调用函数

    Args:
        llm: LangChain LLM实例
        messages: 消息列表
        extra_body: 额外的请求参数
        task_name: 任务名称（用于日志）
        enable_progress: 是否启用进度跟踪

    Returns:
        聚合后的AIMessage响应
    """
    handler = StreamResponseHandler()

    callback = None
    if enable_progress:
        progress = StreamingProgress(task_name)
        callback = progress.on_chunk_received

    try:
        result = await handler.stream_llm_response(
            llm, messages, extra_body, callback
        )

        if enable_progress:
            progress.finish()

        # The Responses API (needed for reasoning_effort with tools) returns content as a
        # list of blocks; the agents expect a plain string, so flatten it to its text.
        if isinstance(result.content, list):
            result.content = "".join(
                block if isinstance(block, str) else block.get("text", "")
                for block in result.content
                if isinstance(block, str) or block.get("type") in ("text", "output_text")
            )

        return result

    except Exception as e:
        logger.error(f"Stream LLM call failed for {task_name}: {e}")
        raise
