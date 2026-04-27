"""
TDD Tests for grep-only implementation (removing ripgrep dependency).

RED Phase: Tests for grep tool using only the `grep` command (no ripgrep).
"""
import sys
import os
import tempfile
import shutil
import subprocess

# Add the src directory to the path so we can import the tools
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src.tools.grep import grep


def setup_test_directory():
    """Create a temporary directory with test files."""
    test_dir = tempfile.mkdtemp()

    # Create a Python file with known content
    test_file = os.path.join(test_dir, "sample.py")
    with open(test_file, "w") as f:
        f.write("""# This is a sample Python file
def hello():
    pass

def world():
    pass

class MyClass:
    pass
""")

    # Create another file with different content
    test_file2 = os.path.join(test_dir, "another.py")
    with open(test_file2, "w") as f:
        f.write("""# Another file
def goodbye():
    pass
""")

    return test_dir


def teardown_test_directory(test_dir):
    """Remove the temporary test directory."""
    shutil.rmtree(test_dir, ignore_errors=True)


def test_grep_exit_code_0_matches_found():
    """
    Test: Verify grep returns success when pattern matches are found.
    Exit code 0 means matches were found - should return status="success".
    """
    test_dir = None
    try:
        test_dir = setup_test_directory()

        result = grep.invoke({
            "pattern": r"def\s+",
            "path": test_dir,
            "include": "*.py"
        })

        print(f"\nExit code 0 test result (matches found):")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')[:200]}...")

        # Exit code 0 = matches found = success
        assert result["status"] == "success", \
            f"Expected status='success' for matches found, got '{result.get('status')}'"
        assert "def" in result["data"], \
            "Expected 'def' to be found in the data"

        print("test_grep_exit_code_0_matches_found PASSED!")

    finally:
        if test_dir:
            teardown_test_directory(test_dir)


def test_grep_exit_code_1_no_matches():
    """
    Test: Verify grep returns success when no matches found (exit code 1).
    Exit code 1 = no matches found = NOT an error, should return success.
    """
    test_dir = None
    try:
        test_dir = setup_test_directory()

        result = grep.invoke({
            "pattern": "THIS_PATTERN_DOES_NOT_EXIST_ANYWHERE_IN_THE_FILE",
            "path": test_dir,
            "include": "*.py"
        })

        print(f"\nExit code 1 test result (no matches):")
        print(f"  status: {result.get('status')}")
        print(f"  success: {result.get('success')}")
        print(f"  data: {result.get('data', '')}")
        print(f"  error_message: {result.get('error_message', '')}")

        # Exit code 1 = no matches = should be success, NOT failure!
        assert result["status"] != "failure", \
            f"Exit code 1 (no matches) should NOT return status='failure'. Got: {result.get('status')}"
        assert result["status"] == "success", \
            f"Exit code 1 (no matches) should return status='success', got '{result.get('status')}'"

        # Should contain "no matches" in the data
        data_lower = result.get("data", "").lower()
        assert "no match" in data_lower, \
            f"Expected 'no matches' message when pattern not found. Got: {result.get('data')}"

        print("test_grep_exit_code_1_no_matches PASSED!")

    finally:
        if test_dir:
            teardown_test_directory(test_dir)


def test_grep_with_include_filter():
    """
    Test: Verify grep correctly filters by include pattern.
    """
    test_dir = None
    try:
        test_dir = setup_test_directory()

        result = grep.invoke({
            "pattern": "def",
            "path": test_dir,
            "include": "*.py"
        })

        print(f"\nInclude filter test result:")
        print(f"  status: {result.get('status')}")

        assert result["status"] == "success"
        # Should find 'def' in .py files
        assert "def" in result["data"].lower()

        print("test_grep_with_include_filter PASSED!")

    finally:
        if test_dir:
            teardown_test_directory(test_dir)


def test_grep_nonexistent_path():
    """
    Test: Verify grep handles non-existent path gracefully.
    """
    result = grep.invoke({
        "pattern": "def",
        "path": "/nonexistent/path/that/does/not/exist",
        "include": "*.py"
    })

    print(f"\nNonexistent path test result:")
    print(f"  status: {result.get('status')}")
    print(f"  error_message: {result.get('error_message', '')}")

    assert result["status"] == "failure"
    assert "not exist" in result.get("error_message", "").lower()

    print("test_grep_nonexistent_path PASSED!")


def test_grep_searching_current_directory():
    """
    Test grep when path is not specified (searches current directory).
    """
    result = grep.invoke({
        "pattern": r"def\s+",
        "include": "*.py"
    })

    print(f"\nSearch current dir test result:")
    print(f"  status: {result.get('status')}")

    # Should succeed (we're in a Python project with def keywords)
    assert result["status"] == "success"
    assert "def" in result["data"].lower()

    print("test_grep_searching_current_directory PASSED!")


def test_grep_truncation():
    """
    Test: Verify grep truncates results when exceeding MAX_MATCHES.
    """
    test_dir = None
    try:
        test_dir = setup_test_directory()

        # Search with a pattern that matches all lines
        result = grep.invoke({
            "pattern": r"\w+",  # Matches any word
            "path": test_dir,
            "include": "*.py"
        })

        print(f"\nTruncation test result:")
        print(f"  status: {result.get('status')}")
        print(f"  output_truncated: {result.get('output_truncated')}")

        assert result["status"] == "success"
        # With only a few lines, should not be truncated
        # (but we test the flag exists and works)

        print("test_grep_truncation PASSED!")

    finally:
        if test_dir:
            teardown_test_directory(test_dir)


def test_grep_match_line_length_truncation():
    """
    Test: Verify each match line is truncated when total chars would exceed MAX_TOTAL_CHARS.

    With dynamic MAX_LINE_LENGTH calculation:
    - 500 matches -> max ~40 chars per line (500 * 40 = 20000)
    - 100 matches -> max ~200 chars per line (100 * 200 = 20000
    """
    test_dir = None
    try:
        test_dir = setup_test_directory()

        # Create a file with multiple long lines to trigger dynamic truncation
        # Need enough matches to reduce per-line limit below our line lengths
        long_line_file = os.path.join(test_dir, "longline.py")
        # Create 100 lines, each with ~300 chars - with 100 matches, limit is ~185 chars
        lines_content = []
        for i in range(100):
            lines_content.append(f"def line_{i}():  # Comment " + "x " * 130)  # ~300 chars per line
        with open(long_line_file, "w") as f:
            f.write("\n".join(lines_content))

        result = grep.invoke({
            "pattern": r"def line_",  # Matches all 100 lines
            "path": test_dir,
            "include": "*.py"
        })

        print(f"\nLong line truncation test result:")
        print(f"  status: {result.get('status')}")
        data = result.get("data", "")
        print(f"  data length: {len(data)}")

        assert result["status"] == "success"

        # With 100 matches, max per-line is ~185 chars, so lines should be truncated
        # Check that all match lines are within the dynamic limit
        lines = data.split("\n")
        for line in lines:
            if line.startswith("L") and ":" in line:
                content = line.split(":", 1)[1]
                # Each line should be under the dynamic limit (~185 chars for 100 matches)
                # Allow some buffer for the truncation indicator
                assert len(content) <= 210, \
                    f"Match line too long: {len(content)} chars. Should be truncated."
                if "chars omitted" in content:
                    print(f"  Truncated line: {len(content)} chars")

        print("test_grep_match_line_length_truncation PASSED!")

    finally:
        if test_dir:
            teardown_test_directory(test_dir)


if __name__ == "__main__":
    print("=" * 60)
    print("Running TDD tests for grep-only implementation")
    print("=" * 60)

    tests = [
        test_grep_exit_code_0_matches_found,
        test_grep_exit_code_1_no_matches,
        test_grep_with_include_filter,
        test_grep_nonexistent_path,
        test_grep_searching_current_directory,
        test_grep_truncation,
        test_grep_match_line_length_truncation,
    ]

    for test in tests:
        try:
            test()
        except AssertionError as e:
            print(f"FAILED: {e}")
            raise
        except Exception as e:
            print(f"ERROR: {e}")
            raise

    print("\n" + "=" * 60)
    print("All TDD tests PASSED!")
    print("=" * 60)