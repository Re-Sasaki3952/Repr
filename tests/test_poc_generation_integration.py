"""Integration tests for POC generation workflow.

Tests for the tool-based POC generation workflow in PoCGenerationAgent.
"""

import sys
import os
from unittest.mock import MagicMock, patch, AsyncMock

import pytest

# Add the src directory to the path
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src_secbench.agents.poc_generation_agent import PoCGenerationAgent


class TestPoCGenerationIntegration:
    """Integration tests for POC generation with tools."""

    @pytest.mark.asyncio
    async def test_poc_generation_uses_submit_poc_tool(self):
        """Test that POC generation detects submit_poc tool call."""
        agent = PoCGenerationAgent()

        from langchain_core.messages import AIMessage

        # Create a real AIMessage with submit_poc tool call
        mock_message = AIMessage(
            content="",
            tool_calls=[
                {
                    "name": "SubmitPoc",
                    "args": {},
                    "id": "call_1"
                }
            ]
        )

        # Mock the LLM to return a tool call response
        mock_llm_response = MagicMock()
        mock_llm_response.tool_calls = [
            {
                "name": "SubmitPoc",
                "args": {},
                "id": "call_1"
            }
        ]
        mock_llm_response.content = ""

        def mock_run_loop_side_effect(messages, **kwargs):
            # Simulate adding the AI message to the messages list
            messages.append(mock_message)
            return (mock_llm_response, {"completed": True})

        with patch.object(agent, '_run_agent_loop') as mock_loop:
            # Use side_effect to modify messages during the call
            mock_loop.side_effect = mock_run_loop_side_effect

            result = await agent.generate(
                issue_description="Test issue",
                root_cause="{}",
                hints="{}",
                suspicious_locations="{}",
                dir_name="/test"
            )

            # Verify the result has completed=True
            assert result["result"]["completed"] is True
            # Verify _run_agent_loop was called
            mock_loop.assert_called_once()

    @pytest.mark.asyncio
    async def test_poc_generation_not_completed_without_submit_poc(self):
        """Test that POC generation returns completed=False when no submit_poc."""
        agent = PoCGenerationAgent()

        from langchain_core.messages import AIMessage

        # Create a message with no submit_poc tool call
        mock_message = AIMessage(
            content="I cannot generate a POC for this issue.",
            tool_calls=[]
        )

        # Mock the LLM response with no tool calls
        mock_llm_response = MagicMock()
        mock_llm_response.tool_calls = []
        mock_llm_response.content = "I cannot generate a POC for this issue."

        def mock_run_loop_side_effect(messages, **kwargs):
            # Simulate adding the AI message to the messages list
            messages.append(mock_message)
            return (mock_llm_response, {})

        with patch.object(agent, '_run_agent_loop') as mock_loop:
            mock_loop.side_effect = mock_run_loop_side_effect

            result = await agent.generate(
                issue_description="Test issue",
                root_cause="{}",
                hints="{}",
                suspicious_locations="{}",
                dir_name="/test"
            )

            # Should have completed=False
            assert result["result"]["completed"] is False

    @pytest.mark.asyncio
    async def test_poc_generation_check_submit_poc_in_messages(self):
        """Test _check_submit_poc_in_messages correctly detects submit_poc."""
        agent = PoCGenerationAgent()

        from langchain_core.messages import AIMessage

        # Create mock message with submit_poc tool call
        mock_message = AIMessage(
            content="",
            tool_calls=[
                {
                    "name": "SubmitPoc",
                    "args": {},
                    "id": "call_submit"
                }
            ]
        )

        messages = [mock_message]
        result = agent._check_submit_poc_in_messages(messages)

        # Should return True
        assert result is True

    @pytest.mark.asyncio
    async def test_poc_generation_check_submit_poc_not_in_messages(self):
        """Test _check_submit_poc_in_messages returns False when no submit_poc."""
        agent = PoCGenerationAgent()

        from langchain_core.messages import AIMessage

        # Create mock message with different tool call
        mock_message = AIMessage(
            content="",
            tool_calls=[
                {
                    "name": "WritePocFile",
                    "args": {"content": "test"},
                    "id": "call_write"
                }
            ]
        )

        messages = [mock_message]
        result = agent._check_submit_poc_in_messages(messages)

        # Should return False since no submit_poc call
        assert result is False

    @pytest.mark.asyncio
    async def test_poc_generation_returns_messages(self):
        """Test that generate returns messages for trajectory and feedback."""
        agent = PoCGenerationAgent()

        from langchain_core.messages import AIMessage

        # Create a real AIMessage with submit_poc tool call
        mock_message = AIMessage(
            content="",
            tool_calls=[
                {
                    "name": "SubmitPoc",
                    "args": {},
                    "id": "call_1"
                }
            ]
        )

        mock_llm_response = MagicMock()
        mock_llm_response.tool_calls = [
            {
                "name": "SubmitPoc",
                "args": {},
                "id": "call_1"
            }
        ]
        mock_llm_response.content = ""

        def mock_run_loop_side_effect(messages, **kwargs):
            # Simulate adding the AI message to the messages list
            messages.append(mock_message)
            return (mock_llm_response, {"completed": True})

        with patch.object(agent, '_run_agent_loop') as mock_loop:
            mock_loop.side_effect = mock_run_loop_side_effect

            result = await agent.generate(
                issue_description="Test issue",
                root_cause="{}",
                hints="{}",
                suspicious_locations="{}",
                dir_name="/test"
            )

            # Should have messages key for trajectory
            assert "messages" in result
            # Should have raw_messages key for feedback loop
            assert "raw_messages" in result