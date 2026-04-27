"""Tests for evaluation utils module."""

import pytest

from src_secbench.evaluation.utils import (
    check_sanitizer_errors,
    extract_sanitizer_report,
)


class TestExtractSanitizerReport:
    """Tests for extract_sanitizer_report function."""

    def test_extract_address_sanitizer_report(self):
        """Test extracting AddressSanitizer report."""
        output = """Some output
==12345==ERROR: AddressSanitizer: heap-buffer-overflow
    #0 0x12345678 in foo
    #1 0x87654321 in bar
==12345==ABORTING
More output"""
        result = extract_sanitizer_report(output)
        assert result is not None
        assert "AddressSanitizer" in result
        assert "ABORTING" in result

    def test_extract_memory_sanitizer_report(self):
        """Test extracting MemorySanitizer report."""
        output = """==54321==ERROR: MemorySanitizer: use-of-uninitialized-value
    #0 0xabcdef in func
==54321==ABORTING"""
        result = extract_sanitizer_report(output)
        assert result is not None
        assert "MemorySanitizer" in result

    def test_no_sanitizer_report(self):
        """Test when no sanitizer report is present."""
        output = "Normal output without any sanitizer errors"
        result = extract_sanitizer_report(output)
        assert result is None

    def test_empty_output(self):
        """Test with empty output."""
        result = extract_sanitizer_report("")
        assert result is None

    def test_none_output(self):
        """Test with None output."""
        result = extract_sanitizer_report(None)
        assert result is None

    def test_warning_sanitizer_report(self):
        """Test extracting WARNING level sanitizer report."""
        output = """==999==WARNING: MemorySanitizer: some-warning
    #0 0x111 in test
==999==ABORTING"""
        result = extract_sanitizer_report(output)
        assert result is not None
        assert "MemorySanitizer" in result

    def test_leak_sanitizer_report(self):
        """Test extracting LeakSanitizer report."""
        output = """==111==ERROR: LeakSanitizer: detected memory leaks
==111==ABORTING"""
        result = extract_sanitizer_report(output)
        assert result is not None
        assert "LeakSanitizer" in result

    def test_undefined_behavior_sanitizer_report(self):
        """Test extracting UndefinedBehaviorSanitizer report."""
        output = """==222==UndefinedBehaviorSanitizer:DEADLYSIGNAL
    #0 0x333 in crash
==222==ABORTING"""
        result = extract_sanitizer_report(output)
        assert result is not None


class TestCheckSanitizerErrors:
    """Tests for check_sanitizer_errors function."""

    def test_has_errors_with_report(self):
        """Test detecting sanitizer errors with report."""
        output = "==123==ERROR: AddressSanitizer: crash\n==123==ABORTING"
        has_errors, report = check_sanitizer_errors(output)
        assert has_errors is True
        assert report is not None

    def test_no_errors(self):
        """Test when no sanitizer errors are present."""
        output = "Normal execution output"
        has_errors, report = check_sanitizer_errors(output)
        assert has_errors is False
        assert report is None

    def test_empty_output(self):
        """Test with empty output."""
        has_errors, report = check_sanitizer_errors("")
        assert has_errors is False
        assert report is None

    def test_multiple_errors_returns_first(self):
        """Test with multiple sanitizer errors returns the first one."""
        output = """==111==ERROR: AddressSanitizer: first
==111==ABORTING
Some other content
==222==ERROR: MemorySanitizer: second
==222==ABORTING"""
        has_errors, report = check_sanitizer_errors(output)
        assert has_errors is True
        assert report is not None
        assert "AddressSanitizer" in report
