import sys
import os

# Add the src directory to the path so we can import the tools
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src.tools.interactive_python import interactive_python
from src.tools.common import set_container_info
from src.docker_container_manager import ContainerInfo


def test_interactive_python_with_mock_container():
    """Test Python code execution with mock container info"""
    # Create a mock container info
    container_info = ContainerInfo(
        container_name="test_container",
        container_id="test_id",
        repo_path_in_container="/testbed",
        local_mount_path="/testbed",
        python_executable="/opt/miniconda3/envs/testbed/bin/python",
        working_directory="/testbed"
    )
    
    # Set container info to simulate Docker environment
    set_container_info(container_info)
    
    # Test basic code execution (this would normally call Docker)
    result = interactive_python.invoke({
        "code": "print('Hello from container!')",
        "description": "Prints Hello from container"
    })
    
    print("Container test result:")
    print(result)
    
    # Note: In a real test, we would mock the Docker execution
    # For now, we're just checking that the code path is correct
    # The actual Docker execution would be tested in integration tests
    
    # Reset container info
    set_container_info(None)
    print("Container test completed!")


if __name__ == "__main__":
    test_interactive_python_with_mock_container()
    print("\nContainer test completed!")