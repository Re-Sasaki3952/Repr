"""
Tests for _truncate_output function in src/tools/common.py

TDD Cycle: RED (failing tests) -> GREEN (implement) -> REFACTOR
"""
import pytest
from src.tools.common import truncate_output


class TestTruncateOutput:
    """Test suite for _truncate_output head-tail truncation strategy."""

    def test_no_truncation_when_under_limit(self):
        """When combined output is under max_chars, no truncation occurs."""
        stdout = "Hello world"
        stderr = ""
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        assert result_stdout == stdout
        assert result_stderr == stderr
        assert was_truncated is False

    def test_no_truncation_when_exactly_at_limit(self):
        """When combined output equals max_chars, no truncation occurs."""
        stdout = "x" * 5000
        stderr = ""
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        assert result_stdout == stdout
        assert was_truncated is False

    def test_truncation_marks_flag_when_over_limit(self):
        """was_truncated flag should be True when output exceeds limit."""
        stdout = "x" * 10000
        stderr = ""
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        assert was_truncated is True

    def test_stdout_preserves_head_and_tail(self):
        """stdout should preserve beginning and ending content when truncated."""
        stdout = "BEGIN" + "x" * 9990 + "END"
        stderr = ""
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        # Should contain beginning
        assert result_stdout.startswith("BEGIN"), f"Expected to start with 'BEGIN', got: {result_stdout[:20]}"
        # Should contain ending
        assert result_stdout.rstrip().endswith("END"), f"Expected to end with 'END', got: {result_stdout[-20:]}"
        # Should have truncation message
        assert "STDOUT TRUNCATED" in result_stdout

    def test_stderr_preserves_head_and_tail(self):
        """stderr should preserve beginning and ending content when truncated."""
        stdout = ""
        stderr = "ERROR" + "x" * 9990 + "END"
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        # Should contain beginning
        assert result_stderr.startswith("ERROR"), f"Expected to start with 'ERROR', got: {result_stderr[:20]}"
        # Should contain ending
        assert result_stderr.rstrip().endswith("END"), f"Expected to end with 'END', got: {result_stderr[-20:]}"
        # Should have truncation message
        assert "STDERR TRUNCATED" in result_stderr

    def test_both_stdout_and_stderr_preserved_when_both_truncated(self):
        """When both stdout and stderr are truncated, both preserve head and tail."""
        stdout = "STDOUT_BEGIN" + "x" * 3000 + "STDOUT_END"
        stderr = "STDERR_BEGIN" + "x" * 3000 + "STDERR_END"
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        assert was_truncated is True
        assert "STDOUT_BEGIN" in result_stdout
        assert "STDOUT_END" in result_stdout
        assert "STDERR_BEGIN" in result_stderr
        assert "STDERR_END" in result_stderr

    def test_empty_stdout_only_stderr_truncated(self):
        """When stdout is empty, stderr gets full space."""
        stdout = ""
        stderr = "ERROR" + "x" * 10000 + "END"
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        assert was_truncated is True
        assert "ERROR" in result_stderr
        assert "END" in result_stderr

    def test_empty_stderr_only_stdout_truncated(self):
        """When stderr is empty, stdout gets full space."""
        stdout = "BEGIN" + "x" * 10000 + "END"
        stderr = ""
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        assert was_truncated is True
        assert "BEGIN" in result_stdout
        assert "END" in result_stdout

    def test_truncation_message_includes_omitted_count(self):
        """Truncation message should indicate how many characters were omitted."""
        stdout = "x" * 10000
        stderr = ""
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        assert "10000" in result_stdout or "chars omitted" in result_stdout.lower()

    def test_default_max_chars_is_5000(self):
        """Default max_chars should be 5000 when not specified."""
        stdout = "x" * 10000
        stderr = ""
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr)

        assert was_truncated is True
        assert "TRUNCATED" in result_stdout

    def test_truncated_stdout_shorter_than_original(self):
        """Truncated stdout should be shorter than original."""
        original_stdout = "BEGIN" + "x" * 10000 + "END"
        stdout = original_stdout
        stderr = ""
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        assert len(result_stdout) < len(original_stdout)
        assert len(result_stdout) <= 5000

    def test_truncated_stderr_shorter_than_original(self):
        """Truncated stderr should be shorter than original."""
        original_stderr = "ERROR" + "x" * 10000 + "END"
        stdout = ""
        stderr = original_stderr
        result_stdout, result_stderr, was_truncated = truncate_output(stdout, stderr, max_chars=5000)

        assert len(result_stderr) < len(original_stderr)