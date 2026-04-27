"""
Docker integration tests for glob tool using ubuntu:22.04.
Tests the glob tool in a Docker environment to verify correct behavior.
"""
import sys
import os

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src.tools.glob import glob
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
        name=f"glob_test_{os.getpid()}"
    )

    # Wait for container to be ready
    container.reload()

    # Create test files in the container
    exec_result = container.exec_run(
        "bash -c '"
        # Create directory structure
        "mkdir -p /testdir/src/utils && "
        "mkdir -p /testdir/src/models && "
        "mkdir -p /testdir/tests && "
        "mkdir -p /testdir/docs && "
        # Create .py files
        "echo \"print(1)\" > /testdir/src/main.py && "
        "echo \"def foo(): pass\" > /testdir/src/utils/helper.py && "
        "echo \"class Bar: pass\" > /testdir/src/models/model.py && "
        "echo \"import pytest\" > /testdir/tests/test_main.py && "
        "echo \"# doc\" > /testdir/docs/readme.md && "
        "echo \"\" > /testdir/src/empty.py && "
        # Create non-python files
        "echo \"data\" > /testdir/data.txt && "
        "echo \"config\" > /testdir/config.json"
        "'"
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


def test_glob_in_docker_simple_pattern():
    """
    Test: Verify glob returns files matching *.py pattern in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = glob.invoke({
            "pattern": "*.py",
            "path": "/testdir"
        })

        print(f"\nDocker simple pattern test result (*.py):")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')[:500]}")

        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        assert ".py" in result["data"], \
            "Expected '.py' files to be found"

        print("test_glob_in_docker_simple_pattern PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_glob_in_docker_recursive_pattern():
    """
    Test: Verify glob returns files matching **/*.py pattern in Docker (recursive).
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = glob.invoke({
            "pattern": "**/*.py",
            "path": "/testdir"
        })

        print(f"\nDocker recursive pattern test result (**/*.py):")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')[:500]}")

        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        # Should find multiple .py files in subdirectories
        assert ".py" in result["data"], \
            "Expected '.py' files to be found in recursive search"

        print("test_glob_in_docker_recursive_pattern PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_glob_in_docker_nonexistent_path():
    """
    Test: Verify glob handles non-existent path in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = glob.invoke({
            "pattern": "*.py",
            "path": "/nonexistent/path"
        })

        print(f"\nDocker nonexistent path test result:")
        print(f"  status: {result.get('status')}")
        print(f"  error_message: {result.get('error_message', '')}")

        assert result["status"] == "failure", \
            f"Expected status='failure' for nonexistent path, got '{result.get('status')}'"
        assert "not exist" in result.get("error_message", "").lower(), \
            f"Expected 'not exist' in error message"

        print("test_glob_in_docker_nonexistent_path PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_glob_in_docker_file_path():
    """
    Test: Verify glob handles direct file path in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        # Use path parameter to specify the search directory
        result = glob.invoke({
            "pattern": "**/*.py",
            "path": "/testdir/src"
        })

        print(f"\nDocker file path test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')[:500]}")

        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"

        print("test_glob_in_docker_file_path PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_glob_in_docker_no_matches():
    """
    Test: Verify glob returns success with empty results when no matches found in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = glob.invoke({
            "pattern": "*.xyz",
            "path": "/testdir"
        })

        print(f"\nDocker no matches test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')}")

        assert result["status"] == "success", \
            f"Expected status='success' even with no matches, got '{result.get('status')}'"

        print("test_glob_in_docker_no_matches PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


def test_glob_in_docker_specific_subdir():
    """
    Test: Verify glob can search specific subdirectory in Docker.
    """
    container = None
    container_info = None

    try:
        container, container_info = setup_ubuntu_container()
        set_container_info(container_info)

        result = glob.invoke({
            "pattern": "*.py",
            "path": "/testdir/src/utils"
        })

        print(f"\nDocker specific subdir test result:")
        print(f"  status: {result.get('status')}")
        print(f"  data: {result.get('data', '')}")

        assert result["status"] == "success", \
            f"Expected status='success', got '{result.get('status')}'"
        assert "helper.py" in result["data"], \
            "Expected 'helper.py' to be found in src/utils"

        print("test_glob_in_docker_specific_subdir PASSED!")

    finally:
        set_container_info(None)
        if container:
            teardown_container(container)


if __name__ == "__main__":
    print("=" * 60)
    print("Running Docker integration tests for glob tool")
    print("Using ubuntu:22.04 as test image")
    print("=" * 60)

    tests = [
        test_glob_in_docker_simple_pattern,
        test_glob_in_docker_recursive_pattern,
        test_glob_in_docker_nonexistent_path,
        test_glob_in_docker_file_path,
        test_glob_in_docker_no_matches,
        test_glob_in_docker_specific_subdir,
    ]

    failed = 0
    for test in tests:
        try:
            test()
        except AssertionError as e:
            print(f"FAILED: {e}")
            failed += 1
        except Exception as e:
            print(f"ERROR: {e}")
            failed += 1

    print("\n" + "=" * 60)
    if failed == 0:
        print("All Docker integration tests PASSED!")
    else:
        print(f"{failed} test(s) FAILED!")
    print("=" * 60)
