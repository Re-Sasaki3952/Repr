"""
Docker integration tests for grep tool using ubuntu:22.04.
Tests the grep tool in a Docker environment to verify correct behavior.
"""
import sys
import os

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src.tools.grep import grep
from src.tools.common import set_container_info
from src.docker_container_manager import DockerContainerManager, ContainerInfo
import docker


def setup_ubuntu_container():
    """Create and start an ubuntu:22.04 container for testing."""
    client = docker.from_env()

    # Create a container from ubuntu:22.04
    container = client.containers.run(
        "ubuntu:22.04",
        command="sleep 3600",  # Keep container running
        detach=True,
        remove=False,
        name=f"grep_test_{os.getpid()}"
    )

    # Wait for container to be ready
    container.reload()

    # Create test files in the container
    exec_result = container.exec_run(
        "bash -c 'mkdir -p /testdir && "
        "echo \"def hello(): pass\" > /testdir/sample.py && "
        "echo \"def world(): pass\" >> /testdir/sample.py && "
        "echo \"class MyClass: pass\" >> /testdir/sample.py && "
        "echo \"def goodbye(): pass\" > /testdir/another.py && "
        "echo \"No match here\" > /testdir/no_match.txt'"
    )

    # Create container info
    container_info = ContainerInfo(
        container_name=container.name,
        container_id=container.id,
        repo_path_in_container="/testdir",
        local_mount_path="/testdir",
        python_executable="/usr/bin/python3",
        working_directory="/testdir",
        host_repo_path=None
    )

    return container, container_info


def teardown_container(container):
    """Stop and remove the container."""
    try:
        container.stop(timeout=5)
        container.remove()
    except Exception as e:
        print(f"Warning: Failed to cleanup container: {e}")


def test_grep_in_docker_matches_found():
    """
    Test: Verify grep returns success when pattern matches are found in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = grep.invoke({
            "pattern": r"def\s+",
            "path": "/testdir",
            "include": "*.py"
        })

        print(f"\nDocker exit code 0 test result (matches found):")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')[:300]}...")

        assert result["status"] == "success", \
            f"Expected status='success' for matches found, got '{result.get('status')}'"
        assert "def" in result["data"].lower(), \
            "Expected 'def' to be found in the data"

        print("test_grep_in_docker_matches_found PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_grep_in_docker_no_matches():
    """
    Test: Verify grep returns success when no matches found in Docker (exit code 1).
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = grep.invoke({
            "pattern": "THIS_PATTERN_DOES_NOT_EXIST",
            "path": "/testdir",
            "include": "*.py"
        })

        print(f"\nDocker exit code 1 test result (no matches):")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')}")

        assert result["status"] != "failure", \
            f"Exit code 1 (no matches) should NOT return status='failure'. Got: {result.get('status')}"
        assert result["status"] == "success", \
            f"Exit code 1 (no matches) should return status='success', got '{result.get('status')}'"

        assert "no match" in result.get("data", "").lower(), \
            f"Expected 'no matches' message. Got: {result.get('data')}"

        print("test_grep_in_docker_no_matches PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_grep_in_docker_nonexistent_path():
    """
    Test: Verify grep handles non-existent path in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = grep.invoke({
            "pattern": "def",
            "path": "/nonexistent/path",
            "include": "*.py"
        })

        print(f"\nDocker nonexistent path test result:")
        print(f"  status: {result.get('status')}")
        print(f"  error_message: {result.get('error_message', '')}")

        assert result["status"] == "failure"
        assert "not exist" in result.get("error_message", "").lower()

        print("test_grep_in_docker_nonexistent_path PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_grep_in_docker_with_include():
    """
    Test: Verify grep with include filter works in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        # Only search .py files
        result = grep.invoke({
            "pattern": "def",
            "path": "/testdir",
            "include": "*.py"
        })

        print(f"\nDocker include filter test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')[:200]}...")

        assert result["status"] == "success"
        assert "def" in result["data"].lower()

        print("test_grep_in_docker_with_include PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_grep_in_docker_astropy_scenario():
    """
    Test: Replicate the astropy__astropy-12907 scenario where grep searches
    for 'class Compound' in a file containing 'class CompoundModel'.

    With extended regex (-E), 'class Compound' matches 'class CompoundModel'
    because 'class Compound' is a prefix of 'class CompoundModel'.

    This is the EXACT scenario from the log:
    - File: /testbed/astropy/modeling/core.py
    - Contains: class CompoundModel: pass
    - Search: grep -rn 'class Compound' /testbed/astropy/modeling/core.py
    - Expected: 1 match (because 'class Compound' is a prefix of 'class CompoundModel')
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        # Create the exact directory structure from the log
        container.exec_run(
            "bash -c 'mkdir -p /testbed/astropy/modeling && "
            "echo \"class CompoundModel: pass\" > /testbed/astropy/modeling/core.py'"
        )

        # Update container info to use /testbed as repo path
        container_info = ContainerInfo(
            container_name=container.name,
            container_id=container.id,
            repo_path_in_container="/testbed",
            local_mount_path="/testbed",
            python_executable="/usr/bin/python3",
            working_directory="/testbed",
            host_repo_path=None
        )
        set_container_info(container_info)

        # Execute the EXACT grep command from the log
        result = grep.invoke({
            "pattern": "class Compound",
            "path": "/testbed/astropy/modeling/core.py",
            "include": "**/*.py"
        })

        print(f"\nDocker astropy scenario test result:")
        print(f"  pattern: 'class Compound'")
        print(f"  path: /testbed/astropy/modeling/core.py")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')}")

        # With -E (extended regex), 'class Compound' matches 'class CompoundModel'
        # because 'class Compound' is a prefix of 'class CompoundModel'
        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        assert "1 match" in result.get("data", "").lower(), \
            f"Expected '1 match' because 'class Compound' is prefix of 'class CompoundModel', got: {result.get('data')}"

        print("test_grep_in_docker_astropy_scenario PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_grep_in_docker_astropy_with_proper_pattern():
    """
    Test: Verify that grep DOES find 'class CompoundModel' when searching for it.

    This complements test_grep_in_docker_astropy_scenario - it shows that
    the pattern 'class Compound' not matching 'class CompoundModel' is correct behavior.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        # Create the exact directory structure from the log using the same pattern as setup_ubuntu_container
        container.exec_run(
            "bash -c 'mkdir -p /testbed/astropy/modeling && "
            "echo \"class CompoundModel: pass\" > /testbed/astropy/modeling/core.py'"
        )

        # Update container info
        container_info = ContainerInfo(
            container_name=container.name,
            container_id=container.id,
            repo_path_in_container="/testbed",
            local_mount_path="/testbed",
            python_executable="/usr/bin/python3",
            working_directory="/testbed",
            host_repo_path=None
        )
        set_container_info(container_info)

        # Verify the file content before searching
        verify_result = container.exec_run("cat /testbed/astropy/modeling/core.py")
        print(f"\n  DEBUG: File content: '{verify_result.output.decode().strip()}'")
        print(f"  DEBUG: Exit code: {verify_result.exit_code}")

        # Also run grep directly to see raw output
        direct_grep = container.exec_run(
            "bash -c 'grep -rn -E --ignore-case \"class CompoundModel\" /testbed/astropy/modeling --include \"**/*.py\"'"
        )
        print(f"  DEBUG: Direct grep exit: {direct_grep.exit_code}")
        print(f"  DEBUG: Direct grep output: '{direct_grep.output.decode().strip()}'")

        # Search for the CORRECT pattern that SHOULD match
        # Use directory path instead of file path when using --include
        result = grep.invoke({
            "pattern": "class CompoundModel",
            "path": "/testbed/astropy/modeling",
            "include": "**/*.py"
        })

        print(f"\nDocker astropy proper pattern test result:")
        print(f"  pattern: 'class CompoundModel'")
        print(f"  path: /testbed/astropy/modeling")
        print(f"  include: **/*.py")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')[:200]}...")

        # This should find 1 match because the line 'class CompoundModel: pass'
        # contains the exact pattern 'class CompoundModel'
        assert result["status"] == "success"
        assert "1 match" in result.get("data", "").lower(), \
            f"Expected '1 match' when searching for 'class CompoundModel', got: {result.get('data')}"

        print("test_grep_in_docker_astropy_with_proper_pattern PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_grep_in_docker_file_path_with_include():
    """
    Test: Verify grep works correctly when path is a FILE (not directory) with --include filter.

    Bug scenario from astropy__astropy-12907:
    - Agent searches for 'extra_writer_pars' in /testbed/astropy/io/ascii/core.py
    - With include filter '*.py' or '**/*.py'
    - Direct grep in container finds the match
    - But tool returns 0 matches

    Root cause: When path is a FILE, --include filter is redundant/incorrect.
    The file path IS the target, not a directory to search with include filter.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        # Create test file at a FILE path (not just directory)
        container.exec_run(
            "bash -c 'mkdir -p /testbed/astropy/io/ascii && "
            "echo \"extra_writer_pars = 1\" > /testbed/astropy/io/ascii/core.py'"
        )

        # Update container info
        container_info = ContainerInfo(
            container_name=container.name,
            container_id=container.id,
            repo_path_in_container="/testbed",
            local_mount_path="/testbed",
            python_executable="/usr/bin/python3",
            working_directory="/testbed",
            host_repo_path=None
        )
        set_container_info(container_info)

        # Direct grep in container - this SHOULD work
        direct_grep = container.exec_run(
            "bash -c 'grep -rn -E --ignore-case extra_writer_pars /testbed/astropy/io/ascii/core.py'"
        )
        print(f"\n  DEBUG: Direct grep exit: {direct_grep.exit_code}")
        print(f"  DEBUG: Direct grep output: '{direct_grep.output.decode().strip()}'")

        # Tool call: search with FILE path + include filter
        result = grep.invoke({
            "pattern": "extra_writer_pars",
            "path": "/testbed/astropy/io/ascii/core.py",
            "include": "*.py"
        })

        print(f"\nDocker file path + include test result:")
        print(f"  pattern: 'extra_writer_pars'")
        print(f"  path: /testbed/astropy/io/ascii/core.py (FILE)")
        print(f"  include: '*.py'")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')}")

        # BUG: This should find 1 match, but returns 0
        # The fix: when path is a FILE, don't apply --include filter
        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        assert "1 match" in result.get("data", ""), \
            f"Expected '1 match' when searching for 'extra_writer_pars' in file, got: {result.get('data')}"

        print("test_grep_in_docker_file_path_with_include PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_grep_in_docker_unescaped_parenthesis():
    """
    Test: Verify grep correctly handles unescaped parentheses in pattern.

    In extended regex (-E), unescaped '(' is a grouping operator.
    To match literal '(', it must be escaped as '\\('.

    Bug scenario: Agent gives pattern 'get_for_model(' which causes
    "Unmatched ( or \\(" error because '(' is not escaped.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        # Create a file with a function call containing parentheses
        container.exec_run(
            "bash -c 'mkdir -p /testdir && "
            "echo \"result = get_for_model(Model, field)\" > /testdir/test.py'"
        )

        # Update container info
        container_info = ContainerInfo(
            container_name=container.name,
            container_id=container.id,
            repo_path_in_container="/testdir",
            local_mount_path="/testdir",
            python_executable="/usr/bin/python3",
            working_directory="/testdir",
            host_repo_path=None
        )
        set_container_info(container_info)

        # Test 1: Without escaping - should FAIL (return code 2)
        result_fail = grep.invoke({
            "pattern": "get_for_model(",
            "path": "/testdir",
            "include": "*.py"
        })

        print(f"\nTest unescaped parenthesis:")
        print(f"  pattern: 'get_for_model('")
        print(f"  status: {result_fail.get('status')}")
        print(f"  error_message: {result_fail.get('error_message', '')}")

        # This should fail with return code 2 due to unmatched parenthesis
        assert result_fail["status"] == "failure", \
            f"Unescaped '(' should cause failure, got status='{result_fail.get('status')}'"
        assert "Unmatched" in result_fail.get("error_message", "") or "return code 2" in result_fail.get("error_message", ""), \
            f"Expected 'Unmatched' error, got: {result_fail.get('error_message')}"

        # Test 2: With proper escaping - should SUCCEED
        result_success = grep.invoke({
            "pattern": r"get_for_model\(",
            "path": "/testdir",
            "include": "*.py"
        })

        print(f"\nTest properly escaped parenthesis:")
        print(f"  pattern: 'get_for_model\\('")
        print(f"  status: {result_success.get('status')}")
        print(f"  data: {result_success.get('data', '')}")

        assert result_success["status"] == "success", \
            f"Escaped '(' should succeed, got status='{result_success.get('status')}'"
        assert "1 match" in result_success.get("data", "").lower(), \
            f"Expected '1 match' for 'get_for_model\\(', got: {result_success.get('data')}"

        print("test_grep_in_docker_unescaped_parenthesis PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


if __name__ == "__main__":
    print("=" * 60)
    print("Running Docker integration tests for grep tool")
    print("Using ubuntu:22.04 as test image")
    print("=" * 60)

    tests = [
        test_grep_in_docker_matches_found,
        test_grep_in_docker_no_matches,
        test_grep_in_docker_nonexistent_path,
        test_grep_in_docker_with_include,
        test_grep_in_docker_astropy_scenario,
        test_grep_in_docker_astropy_with_proper_pattern,
        test_grep_in_docker_file_path_with_include,
        test_grep_in_docker_unescaped_parenthesis,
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
    print("All Docker integration tests PASSED!")
    print("=" * 60)