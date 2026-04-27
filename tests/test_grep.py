"""
TDD Test for grep tool exit code handling.

RED Phase: Write tests for exit code 1 (no matches) and exit code 0 (matches found).
These tests verify the grep tool correctly distinguishes between:
- Exit code 0: matches found (success)
- Exit code 1: no matches found (success, not failure)
"""
import sys
import os
import tempfile
import shutil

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

    return test_dir


def teardown_test_directory(test_dir):
    """Remove the temporary test directory."""
    shutil.rmtree(test_dir, ignore_errors=True)


def test_grep_exit_code_0_matches_found():
    """
    RED Test: Verify grep returns success when pattern matches are found.

    Exit code 0 means matches were found - should return status="success".
    """
    test_dir = None
    try:
        test_dir = setup_test_directory()

        result = grep.invoke({
            "pattern": "def\\s+",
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
    RED Test: Verify grep returns success (not failure) when no matches found.

    Exit code 1 means no matches were found - this is NOT an error,
    it should return status="success" with a "no matches found" message.
    """
    test_dir = None
    try:
        test_dir = setup_test_directory()

        # Search for a pattern that definitely doesn't exist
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


def test_grep_searching_current_directory():
    """
    Test grep when path is not specified (searches current directory).
    Exit code 0 case.
    """
    result = grep.invoke({
        "pattern": "def\\s+",
        "include": "*.py"
    })

    print(f"\nSearch current dir test result:")
    print(f"  status: {result.get('status')}")

    # Should succeed (we're in a Python project with def keywords)
    assert result["status"] == "success"
    assert "def" in result["data"]

    print("test_grep_searching_current_directory PASSED!")


if __name__ == "__main__":
    print("=" * 60)
    print("Running TDD tests for grep tool exit code handling")
    print("=" * 60)

    print("\n--- RED PHASE: Writing tests first ---\n")

    print("\n--- GREEN PHASE: Running tests to verify fix ---\n")
    try:
        test_grep_exit_code_0_matches_found()
    except AssertionError as e:
        print(f"FAILED: {e}")
        raise

    try:
        test_grep_exit_code_1_no_matches()
    except AssertionError as e:
        print(f"FAILED: {e}")
        raise

    try:
        test_grep_searching_current_directory()
    except AssertionError as e:
        print(f"FAILED: {e}")
        raise

    print("\n" + "=" * 60)
    print("All TDD tests PASSED!")
    print("=" * 60)