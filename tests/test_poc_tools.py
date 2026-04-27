"""Unit tests for POC tools module

Tests for write_poc_file and submit_poc tools used in SecBench POC generation.
"""

import sys
import os
from unittest.mock import MagicMock, patch

import pytest

# Add the src directory to the path
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from src_secbench.tools.poc_tools import write_poc_file, submit_poc
from src_secbench.tools.common import set_container_info
from src_secbench.docker import ContainerInfo


class TestWritePocFile:
    """Tests for write_poc_file tool"""

    def setup_method(self):
        """Reset container info before each test"""
        set_container_info(None)

    def test_write_poc_file_no_container_context(self):
        """Test write_poc_file fails when no container context is set"""
        result = write_poc_file.invoke({
            "content": "print('test')"
        })
        
        assert result["status"] == "failure"
        assert "No container context" in result["error_message"]

    @patch("src_secbench.tools.poc_tools.get_container_manager")
    def test_write_poc_file_success_default_filename(self, mock_get_manager):
        """Test write_poc_file success case with default filename"""
        # Setup mock container info
        container_info = ContainerInfo(
            container_id="test_container_id",
            container_name="test_container",
            instance_id="test.instance",
            work_dir="/src/test",
            image_name="test:image"
        )
        set_container_info(container_info)
        
        # Setup mock container manager
        mock_manager = MagicMock()
        mock_manager.write_file_in_container.return_value = True
        mock_get_manager.return_value = mock_manager
        
        # Execute tool with default filename
        poc_content = "#!/usr/bin/env python3\nprint('POC test')"
        result = write_poc_file.invoke({
            "content": poc_content
        })
        
        # Verify result
        assert result["status"] == "success"
        assert result["data"]["poc_path"] == "/testcase/poc"
        assert result["data"]["size"] == len(poc_content)
        
        # Verify container manager was called correctly
        mock_manager.write_file_in_container.assert_called_once_with(
            container_info,
            "/testcase/poc",
            poc_content
        )

    @patch("src_secbench.tools.poc_tools.get_container_manager")
    def test_write_poc_file_success_custom_filename(self, mock_get_manager):
        """Test write_poc_file success case with custom filename"""
        # Setup mock container info
        container_info = ContainerInfo(
            container_id="test_container_id",
            container_name="test_container",
            instance_id="test.instance",
            work_dir="/src/test",
            image_name="test:image"
        )
        set_container_info(container_info)
        
        # Setup mock container manager
        mock_manager = MagicMock()
        mock_manager.write_file_in_container.return_value = True
        mock_get_manager.return_value = mock_manager
        
        # Execute tool with custom filename
        poc_content = "int main() { return 0; }"
        result = write_poc_file.invoke({
            "content": poc_content,
            "filename": "poc.js"
        })
        
        # Verify result
        assert result["status"] == "success"
        assert result["data"]["poc_path"] == "/testcase/poc.js"
        assert result["data"]["size"] == len(poc_content)
        
        # Verify container manager was called correctly
        mock_manager.write_file_in_container.assert_called_once_with(
            container_info,
            "/testcase/poc.js",
            poc_content
        )

    @patch("src_secbench.tools.poc_tools.get_container_manager")
    def test_write_poc_file_write_failure(self, mock_get_manager):
        """Test write_poc_file when write operation fails"""
        # Setup mock container info
        container_info = ContainerInfo(
            container_id="test_container_id",
            container_name="test_container",
            instance_id="test.instance",
            work_dir="/src/test",
            image_name="test:image"
        )
        set_container_info(container_info)
        
        # Setup mock container manager that fails to write
        mock_manager = MagicMock()
        mock_manager.write_file_in_container.return_value = False
        mock_get_manager.return_value = mock_manager
        
        # Execute tool
        result = write_poc_file.invoke({
            "content": "print('test')"
        })
        
        # Verify result
        assert result["status"] == "failure"
        assert "Failed to write POC file" in result["error_message"]

    @patch("src_secbench.tools.poc_tools.get_container_manager")
    def test_write_poc_file_various_extensions(self, mock_get_manager):
        """Test write_poc_file with various file extensions"""
        container_info = ContainerInfo(
            container_id="test_id",
            container_name="test_name",
            instance_id="test.instance",
            work_dir="/src/test",
            image_name="test:image"
        )
        set_container_info(container_info)
        
        mock_manager = MagicMock()
        mock_manager.write_file_in_container.return_value = True
        mock_get_manager.return_value = mock_manager
        
        # Test with .js extension
        result = write_poc_file.invoke({"content": "test", "filename": "poc.js"})
        assert result["data"]["poc_path"] == "/testcase/poc.js"
        
        # Test with .rb extension
        result = write_poc_file.invoke({"content": "test", "filename": "poc.rb"})
        assert result["data"]["poc_path"] == "/testcase/poc.rb"
        
        # Test with .py extension
        result = write_poc_file.invoke({"content": "test", "filename": "poc.py"})
        assert result["data"]["poc_path"] == "/testcase/poc.py"


class TestSubmitPoc:
    """Tests for submit_poc tool"""

    def test_submit_poc_returns_success(self):
        """Test submit_poc always returns success"""
        result = submit_poc.invoke({})
        
        assert result["status"] == "success"
        assert result["data"]["message"] == "POC generation complete"
        assert result["data"]["ready"] is True

    def test_submit_poc_with_any_args(self):
        """Test submit_poc ignores extra arguments gracefully"""
        result = submit_poc.invoke({"extra_arg": "ignored"})
        
        assert result["status"] == "success"

