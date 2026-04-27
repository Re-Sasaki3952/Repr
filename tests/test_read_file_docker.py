"""
Docker integration tests for read_file tool using ubuntu:22.04.
Tests the read_file tool in a Docker environment to verify correct behavior.
"""
import sys
import os

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src.tools.read_file import read_file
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
        name=f"readfile_test_{os.getpid()}"
    )

    # Wait for container to be ready
    container.reload()

    # Create test files in the container
    exec_result = container.exec_run(
        "bash -c 'mkdir -p /testdir && "
        "echo \"Line 1: Hello World\" > /testdir/sample.txt && "
        "echo \"Line 2: Second Line\" >> /testdir/sample.txt && "
        "echo \"Line 3: Third Line\" >> /testdir/sample.txt && "
        "echo \"Line 4: Fourth Line\" >> /testdir/sample.txt && "
        "echo \"Line 5: Fifth Line\" >> /testdir/sample.txt && "
        "echo \"Line 6: Sixth Line\" >> /testdir/sample.txt && "
        "echo \"Line 7: Seventh Line\" >> /testdir/sample.txt && "
        "echo \"Line 8: Eighth Line\" >> /testdir/sample.txt && "
        "echo \"Line 9: Ninth Line\" >> /testdir/sample.txt && "
        "echo \"Line 10: Tenth Line\" >> /testdir/sample.txt && "
        "echo -n \"\" > /testdir/empty.txt && "
        "echo \"Python code here\" > /testdir/sample.py && "
        "echo \"def foo(): pass\" >> /testdir/sample.py && "
        "echo \"class MyClass: pass\" >> /testdir/sample.py'"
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


def test_read_file_in_docker_success():
    """
    Test: Verify read_file returns success when reading an existing file in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = read_file.invoke({
            "file_path": "/testdir/sample.txt"
        })

        print(f"\nDocker read success test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data (first 200 chars): {result.get('data', '')[:200]}")

        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        assert "Line 1" in result["data"], \
            "Expected 'Line 1' to be found in the data"

        print("test_read_file_in_docker_success PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_read_file_in_docker_with_offset_and_limit():
    """
    Test: Verify read_file with offset and limit works in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = read_file.invoke({
            "file_path": "/testdir/sample.txt",
            "offset": 3,
            "limit": 2
        })

        print(f"\nDocker offset+limit test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')}")

        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        # Line 3 should be the first line returned due to offset
        assert "Line 3" in result["data"], \
            f"Expected 'Line 3' to be first line with offset=3, got: {result.get('data')}"
        # Should contain Line 3 and Line 4 (limit=2)
        assert "Line 4" in result["data"], \
            f"Expected 'Line 4' to be in output with limit=2, got: {result.get('data')}"

        print("test_read_file_in_docker_with_offset_and_limit PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_read_file_in_docker_nonexistent_file():
    """
    Test: Verify read_file handles non-existent file in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = read_file.invoke({
            "file_path": "/testdir/nonexistent_file.txt"
        })

        print(f"\nDocker nonexistent file test result:")
        print(f"  status: {result.get('status')}")
        print(f"  error_message: {result.get('error_message', '')}")

        assert result["status"] == "failure", \
            f"Expected status='failure' for nonexistent file, got '{result.get('status')}'"
        assert "not found" in result.get("error_message", "").lower(), \
            f"Expected 'not found' in error message, got: {result.get('error_message')}"

        print("test_read_file_in_docker_nonexistent_file PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_read_file_in_docker_empty_file():
    """
    Test: Verify read_file handles empty file in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = read_file.invoke({
            "file_path": "/testdir/empty.txt"
        })

        print(f"\nDocker empty file test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')}")

        assert result["status"] == "success", \
            f"Expected status='success' for empty file, got '{result.get('status')}'"
        # Empty files should return a warning message
        assert "empty" in result.get("data", "").lower() or result.get("data", "").strip() == "", \
            f"Expected empty file warning or empty data, got: {result.get('data')}"

        print("test_read_file_in_docker_empty_file PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_read_file_in_docker_with_only_offset():
    """
    Test: Verify read_file with only offset (no limit) works in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = read_file.invoke({
            "file_path": "/testdir/sample.txt",
            "offset": 5
        })

        print(f"\nDocker offset only test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data (first 200 chars): {result.get('data', '')[:200]}")

        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        # Should start from Line 5
        assert "Line 5" in result["data"], \
            f"Expected 'Line 5' to be first line with offset=5, got: {result.get('data')}"

        print("test_read_file_in_docker_with_only_offset PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_read_file_in_docker_with_only_limit():
    """
    Test: Verify read_file with only limit (no offset) works in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = read_file.invoke({
            "file_path": "/testdir/sample.txt",
            "limit": 3
        })

        print(f"\nDocker limit only test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')}")

        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        # Should contain only first 3 lines
        assert "Line 1" in result["data"], \
            f"Expected 'Line 1' to be in output, got: {result.get('data')}"
        assert "Line 2" in result["data"], \
            f"Expected 'Line 2' to be in output, got: {result.get('data')}"
        assert "Line 3" in result["data"], \
            f"Expected 'Line 3' to be in output, got: {result.get('data')}"
        assert "Line 4" not in result["data"], \
            f"Line 4 should NOT be in output with limit=3, got: {result.get('data')}"

        print("test_read_file_in_docker_with_only_limit PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_read_file_in_docker_py_file():
    """
    Test: Verify read_file can read Python files in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = read_file.invoke({
            "file_path": "/testdir/sample.py"
        })

        print(f"\nDocker Python file test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')}")

        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        assert "Python" in result["data"], \
            f"Expected 'Python' to be found in the data, got: {result.get('data')}"
        assert "def foo" in result["data"], \
            f"Expected 'def foo' to be found in the data, got: {result.get('data')}"

        print("test_read_file_in_docker_py_file PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_read_file_in_docker_directory():
    """
    Test: Verify read_file handles directory path in Docker.

    The function should return failure for directory paths, similar to local mode.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = read_file.invoke({
            "file_path": "/testdir"
        })

        print(f"\nDocker directory path test result:")
        print(f"  status: {result.get('status')}")
        print(f"  error_message: {result.get('error_message', '')}")

        # Docker mode should detect directories and return failure
        assert result["status"] == "failure", \
            f"Expected status='failure' for directory path, got '{result.get('status')}'"
        assert "directory" in result.get("error_message", "").lower(), \
            f"Expected 'directory' in error message, got: {result.get('error_message')}"

        print("test_read_file_in_docker_directory PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


if __name__ == "__main__":
    print("=" * 60)
    print("Running Docker integration tests for read_file tool")
    print("Using ubuntu:22.04 as test image")
    print("=" * 60)

    tests = [
        test_read_file_in_docker_success,
        test_read_file_in_docker_with_offset_and_limit,
        test_read_file_in_docker_nonexistent_file,
        test_read_file_in_docker_empty_file,
        test_read_file_in_docker_with_only_offset,
        test_read_file_in_docker_with_only_limit,
        test_read_file_in_docker_py_file,
        test_read_file_in_docker_directory,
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
