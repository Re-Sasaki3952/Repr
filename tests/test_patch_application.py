import sys
import os
import unittest
from unittest.mock import Mock, patch

# Add the src directory to the path so we can import the modules
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src.docker_container_manager import DockerContainerManager, ContainerInfo


class TestPatchApplication(unittest.TestCase):
    def setUp(self):
        """Set up test fixtures before each test method."""
        # Mock the Docker client to avoid needing Docker daemon
        self.mock_docker_client = Mock()
        
        # Create a mock container info
        self.container_info = ContainerInfo(
            container_name="test_container",
            container_id="test_id",
            repo_path_in_container="/testbed",
            local_mount_path="/testbed",
            python_executable="/opt/miniconda3/envs/testbed/bin/python",
            working_directory="/testbed"
        )

    @patch('src.docker_container_manager.docker')
    def test_apply_patch_in_container_success(self, mock_docker):
        """Test successful patch application"""
        # Mock the Docker client
        mock_docker.from_env.return_value = self.mock_docker_client
        
        # Mock the container
        mock_container = Mock()
        self.mock_docker_client.containers.get.return_value = mock_container
        
        # Mock successful write patch file
        mock_write_result = Mock()
        mock_write_result.exit_code = 0
        mock_write_result.output = b""
        
        # Mock successful patch apply
        mock_apply_result = Mock()
        mock_apply_result.exit_code = 0
        mock_apply_result.output = b"Applied patch successfully"
        
        # Mock cleanup result
        mock_cleanup_result = Mock()
        mock_cleanup_result.exit_code = 0
        
        # Configure mock to return different results for different calls
        call_count = 0
        def side_effect(*args, **kwargs):
            nonlocal call_count
            call_count += 1
            if call_count == 1:
                return mock_write_result  # Write patch file
            elif call_count == 2:
                return mock_apply_result  # Apply patch
            else:
                return mock_cleanup_result  # Cleanup
        
        mock_container.exec_run.side_effect = side_effect
        
        # Create DockerContainerManager instance (this will use the mocked docker)
        with patch.object(DockerContainerManager, '__init__', lambda x: setattr(x, 'client', self.mock_docker_client) or None):
            docker_manager = DockerContainerManager()
            docker_manager.client = self.mock_docker_client
        
        # Test patch content
        patch_content = """diff --git a/test.py b/test.py
index 1234567..7654321 100644
--- a/test.py
+++ b/test.py
@@ -1,1 +1,1 @@
-print('Hello')
+print('Hello, World!')
"""
        
        # Call the method
        success, message = docker_manager.apply_patch_in_container(self.container_info, patch_content)
        
        # Assertions
        self.assertTrue(success)
        self.assertIn(">>>>> Applied Patch", message)
        
        # Verify the calls were made
        self.assertEqual(mock_container.exec_run.call_count, 3)  # write + apply + cleanup
        
        # Check that we used the correct user and workdir for apply command
        apply_call = mock_container.exec_run.call_args_list[1]
        self.assertEqual(apply_call[0][0], "git apply --verbose /tmp/patch.diff")
        self.assertEqual(apply_call[1]['workdir'], '/testbed')
        self.assertEqual(apply_call[1]['user'], 'root')
        
        # Check that we used the correct user and workdir for cleanup command
        cleanup_call = mock_container.exec_run.call_args_list[2]
        self.assertEqual(cleanup_call[0][0], "rm -f /tmp/patch.diff")
        self.assertEqual(cleanup_call[1]['user'], 'root')

    @patch('src.docker_container_manager.docker')
    def test_apply_patch_in_container_failure(self, mock_docker):
        """Test failed patch application"""
        # Mock the Docker client
        mock_docker.from_env.return_value = self.mock_docker_client
        
        # Mock the container
        mock_container = Mock()
        self.mock_docker_client.containers.get.return_value = mock_container
        
        # Mock successful write patch file
        mock_write_result = Mock()
        mock_write_result.exit_code = 0
        mock_write_result.output = b""
        
        # Mock failed patch apply for all commands
        mock_apply_result = Mock()
        mock_apply_result.exit_code = 1
        mock_apply_result.output = b"error: patch failed"
        
        # Mock cleanup result
        mock_cleanup_result = Mock()
        mock_cleanup_result.exit_code = 0
        
        # Configure mock to return different results for different calls
        call_count = 0
        def side_effect(*args, **kwargs):
            nonlocal call_count
            call_count += 1
            if call_count == 1:
                return mock_write_result   # Write patch file
            elif call_count in [2, 3, 4]:
                return mock_apply_result   # Apply attempts
            else:
                return mock_cleanup_result  # Cleanup
        
        mock_container.exec_run.side_effect = side_effect
        
        # Create DockerContainerManager instance (this will use the mocked docker)
        with patch.object(DockerContainerManager, '__init__', lambda x: setattr(x, 'client', self.mock_docker_client) or None):
            docker_manager = DockerContainerManager()
            docker_manager.client = self.mock_docker_client
        
        # Test patch content
        patch_content = """invalid patch content"""
        
        # Call the method
        success, message = docker_manager.apply_patch_in_container(self.container_info, patch_content)
        
        # Assertions
        self.assertFalse(success)
        self.assertIn(">>>>> Patch Apply Failed", message)
        
        # Verify all calls were made
        self.assertEqual(mock_container.exec_run.call_count, 5)  # write + 3 apply attempts + cleanup
        
        # Check that we tried all three apply commands
        apply_calls = [mock_container.exec_run.call_args_list[i][0][0] for i in range(1, 4)]
        expected_commands = [
            "git apply --verbose /tmp/patch.diff",
            "git apply --verbose --reject /tmp/patch.diff",
            "patch --batch --fuzz=5 -p1 -i /tmp/patch.diff"
        ]
        self.assertEqual(apply_calls, expected_commands)


if __name__ == '__main__':
    unittest.main()