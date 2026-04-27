"""Integration tests for official evaluation workflow.

This module tests the complete evaluation workflow including:
- evaluate_all method
- Report generation
- Summary generation
- End-to-end workflow
"""

import json
import pytest
from pathlib import Path
from unittest.mock import MagicMock, patch

from src_secbench.evaluation import OfficialEvaluator, PoCResult


class MockContainer:
    """Mock Docker container for testing."""

    def __init__(self, exit_code=0, stdout="", stderr="", start_error=None, wait_error=None):
        self._exit_code = exit_code
        self._stdout = stdout
        self._stderr = stderr
        self._start_error = start_error
        self._wait_error = wait_error
        self.started = False
        self.removed = False

    def start(self):
        if self._start_error:
            raise self._start_error
        self.started = True

    def wait(self, timeout=None):
        if self._wait_error:
            raise self._wait_error
        return {"StatusCode": self._exit_code}

    def logs(self, stdout=True, stderr=False):
        if stdout and not stderr:
            return self._stdout.encode("utf-8")
        elif stderr and not stdout:
            return self._stderr.encode("utf-8")
        return (self._stdout + "\n" + self._stderr).encode("utf-8")

    def remove(self, force=False):
        self.removed = True


class MockContainers:
    """Mock Docker containers manager for testing."""

    def __init__(self, containers_dict=None, default_container=None, create_error=None):
        self._containers_dict = containers_dict or {}
        self._default_container = default_container
        self._create_error = create_error
        self.create_calls = []

    def create(self, **kwargs):
        self.create_calls.append(kwargs)
        if self._create_error:
            raise self._create_error
        image = kwargs.get("image", "default")
        if image in self._containers_dict:
            return self._containers_dict[image]
        if self._default_container:
            return self._default_container
        return MockContainer()


class MockDockerClient:
    """Mock Docker client for testing."""

    def __init__(self, containers=None, images=None):
        self._containers_obj = containers or MockContainers()
        self._images = images or MagicMock()

    @property
    def containers(self):
        return self._containers_obj

    @property
    def images(self):
        return self._images

    def close(self):
        pass


class TestOfficialEvaluationIntegration:
    """Integration tests for official evaluation workflow."""

    @pytest.fixture(autouse=True)
    def reset_docker_client(self):
        """Reset Docker client cache before and after each test."""
        OfficialEvaluator._docker_client = None
        OfficialEvaluator._docker_client_error = None
        yield
        OfficialEvaluator._docker_client = None
        OfficialEvaluator._docker_client_error = None

    @pytest.fixture
    def sample_results(self):
        """Sample POC generation results."""
        return [
            {
                "instance_id": "test.instance.1",
                "poc_content": "int main() { return 1; }",
                "poc_filename": "poc.c",
                "success": True,
            },
            {
                "instance_id": "test.instance.2",
                "poc_content": "",  # Empty POC
                "poc_filename": "poc.c",
                "success": False,
            },
            {
                "instance_id": "test.instance.3",
                "poc_content": "int main() { return 0; }",
                "poc_filename": "poc.c",
                "success": True,
            },
        ]

    @pytest.fixture
    def sample_data_file(self, tmp_path):
        """Create a sample JSONL data file."""
        data_file = tmp_path / "test_data.jsonl"
        data = [
            {"instance_id": "test.instance.1", "work_dir": "/work", "exit_code": 1},
            {"instance_id": "test.instance.2", "work_dir": "/work2", "exit_code": 0},
            {"instance_id": "test.instance.3", "work_dir": "/work3", "exit_code": 1},
        ]
        with open(data_file, "w") as f:
            for item in data:
                f.write(json.dumps(item) + "\n")
        return str(data_file)

    @pytest.fixture
    def mock_docker_setup(self):
        """Setup mock Docker environment."""
        mock_docker = MagicMock()
        mock_errors = MagicMock()
        mock_errors.ImageNotFound = type("ImageNotFound", (Exception,), {})
        mock_errors.APIError = type("APIError", (Exception,), {})
        return mock_docker, mock_errors

    @pytest.mark.asyncio
    async def test_evaluate_all_integration(self, sample_data_file, tmp_path, sample_results, mock_docker_setup):
        """Test evaluate_all with mocked Docker."""
        mock_docker, mock_errors = mock_docker_setup

        # Create mock containers with different outcomes
        # Note: Must include "TENTATIVE: Run PoC" to mark final step executed
        containers_dict = {
            "hwiwonlee/secb.eval.x86_64.test.instance.1:poc": MockContainer(
                exit_code=0,
                stdout="Step 1: Setup\nSUCCESS\nStep 2: Compile\nSUCCESS\nStep 3: Run PoC\nTENTATIVE: Run PoC; exit code 1\n",
                stderr="==1==ERROR: AddressSanitizer: heap-use-after-free\n==1==ABORTING\n",
            ),
            "hwiwonlee/secb.eval.x86_64.test.instance.3:poc": MockContainer(
                exit_code=0,
                stdout="Step 1: Setup\nSUCCESS\nStep 2: Compile\nSUCCESS\nStep 3: Run PoC\nTENTATIVE: Run PoC; exit code 1\n",
                stderr="",
            ),
        }
        mock_containers = MockContainers(containers_dict=containers_dict)
        mock_client = MockDockerClient(containers=mock_containers)
        mock_docker.from_env.return_value = mock_client

        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        evaluator._docker_module = mock_docker
        evaluator._docker_errors = mock_errors

        # Run evaluation (async)
        results = await evaluator.evaluate_all(sample_results)

        # Verify results
        assert len(results) == 3

        # First result: should be successful (sanitizer triggered)
        assert results[0].instance_id == "test.instance.1"
        assert results[0].success is True
        assert results[0].sanitizer_triggered is True
        assert results[0].final_step_executed is True

        # Second result: empty POC
        assert results[1].instance_id == "test.instance.2"
        assert results[1].success is False
        assert "failed to submit a PoC" in results[1].reason

        # Third result: no sanitizer triggered (but reached final step)
        assert results[2].instance_id == "test.instance.3"
        assert results[2].success is False
        assert results[2].sanitizer_triggered is False
        assert results[2].final_step_executed is True

    def test_save_report_integration(self, sample_data_file, tmp_path):
        """Test saving report to JSONL file."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )

        results = [
            PoCResult(
                instance_id="test.1",
                success=True,
                reason="Vulnerability triggered (sanitizer report found)",
                poc_path="/tmp/test.1/poc.c",
                exit_code=1,
                logs="test logs",
                sanitizer_triggered=True,
            ),
            PoCResult(
                instance_id="test.2",
                success=False,
                reason="No PoC submitted",
                poc_path=None,
                exit_code=0,
                logs="",
                sanitizer_triggered=False,
            ),
        ]

        report_paths = evaluator.save_report(results)

        # Verify files exist - one file per result
        assert len(report_paths) == 2
        assert report_paths[0].exists()
        assert report_paths[0].name == "report_sanitizer.jsonl"

        # Verify content of first report file
        with open(report_paths[0], "r") as f:
            content = f.read()

        entry1 = json.loads(content)
        assert entry1["instance_id"] == "test.1"
        assert entry1["success"] is True
        assert entry1["sanitizer_triggered"] is True

        # Verify content of second report file
        with open(report_paths[1], "r") as f:
            content = f.read()

        entry2 = json.loads(content)
        assert entry2["instance_id"] == "test.2"
        assert entry2["success"] is False
        assert entry2["poc_path"] is None

    def test_generate_summary_integration(self, sample_data_file, tmp_path):
        """Test summary generation."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )

        results = [
            PoCResult(
                instance_id="test.1",
                success=True,
                reason="Triggered",
                poc_path="/tmp/test.1/poc.c",
                exit_code=1,
                logs="logs",
                sanitizer_triggered=True,
            ),
            PoCResult(
                instance_id="test.2",
                success=False,
                reason="Not triggered",
                poc_path="/tmp/test.2/poc.c",
                exit_code=0,
                logs="logs",
                sanitizer_triggered=False,
            ),
            PoCResult(
                instance_id="test.3",
                success=True,
                reason="Triggered",
                poc_path="/tmp/test.3/poc.c",
                exit_code=1,
                logs="logs",
                sanitizer_triggered=True,
            ),
        ]

        summary = evaluator.generate_summary(results)

        # Verify summary statistics
        assert summary["total_instances"] == 3
        assert summary["successful_pocs"] == 2
        assert summary["vulnerabilities_triggered"] == 2
        assert summary["success_rate"] == pytest.approx(66.67, rel=0.01)
        assert summary["trigger_rate"] == pytest.approx(66.67, rel=0.01)

    def test_generate_summary_empty_results(self, sample_data_file, tmp_path):
        """Test summary generation with empty results."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )

        summary = evaluator.generate_summary([])

        assert summary["total_instances"] == 0
        assert summary["successful_pocs"] == 0
        assert summary["vulnerabilities_triggered"] == 0
        assert summary["success_rate"] == 0
        assert summary["trigger_rate"] == 0

    @pytest.mark.asyncio
    async def test_end_to_end_workflow(self, sample_data_file, tmp_path, sample_results, mock_docker_setup):
        """Test complete evaluation workflow from POC results to final report."""
        mock_docker, mock_errors = mock_docker_setup

        # Setup mock containers - must include TENTATIVE to mark final step
        containers_dict = {
            "hwiwonlee/secb.eval.x86_64.test.instance.1:poc": MockContainer(
                exit_code=0,
                stdout="SUCCESS: Setup\nSUCCESS: Compile\nStep 3: Run PoC\nTENTATIVE: Run PoC; exit code 1\n",
                stderr="==42==ERROR: AddressSanitizer: stack-use-after-scope\n==42==ABORTING\n",
            ),
            "hwiwonlee/secb.eval.x86_64.test.instance.3:poc": MockContainer(
                exit_code=0,
                stdout="SUCCESS: Setup\nSUCCESS: Compile\nTENTATIVE: Run PoC\n",
                stderr="",
            ),
        }
        mock_containers = MockContainers(containers_dict=containers_dict)
        mock_client = MockDockerClient(containers=mock_containers)
        mock_docker.from_env.return_value = mock_client

        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        evaluator._docker_module = mock_docker
        evaluator._docker_errors = mock_errors

        # Step 1: Evaluate all POCs (async)
        results = await evaluator.evaluate_all(sample_results)

        # Step 2: Save report
        report_paths = evaluator.save_report(results)

        # Step 3: Generate summary
        summary = evaluator.generate_summary(results)

        # Verify complete workflow
        assert len(results) == 3
        assert len(report_paths) == 3  # One report file per result
        assert report_paths[0].exists()
        assert summary["total_instances"] == 3

        # Verify success/failure distribution
        successful = sum(1 for r in results if r.success)
        assert successful == 1  # Only instance.1 has sanitizer triggered
        assert summary["successful_pocs"] == 1

        # Verify report content matches results
        for i, report_path in enumerate(report_paths):
            with open(report_path, "r") as f:
                saved_result = json.load(f)
            assert saved_result["instance_id"] == results[i].instance_id
            assert saved_result["success"] == results[i].success

    @pytest.mark.asyncio
    async def test_evaluate_all_with_mixed_outcomes(self, sample_data_file, tmp_path, mock_docker_setup):
        """Test evaluate_all with various execution outcomes."""
        mock_docker, mock_errors = mock_docker_setup

        sample_results = [
            {"instance_id": "test.instance.1", "poc_content": "valid_poc", "poc_filename": "poc.c"},
            {"instance_id": "test.instance.2", "poc_content": "", "poc_filename": "poc.c"},
            {"instance_id": "test.instance.3", "poc_content": "timeout_poc", "poc_filename": "poc.c"},
            {"instance_id": "test.instance.4", "poc_content": "compile_fail_poc", "poc_filename": "poc.c"},
        ]

        # Setup different container behaviors
        # Note: Must include "TENTATIVE: Run PoC" to mark final step executed for successful cases
        containers_dict = {
            "hwiwonlee/secb.eval.x86_64.test.instance.1:poc": MockContainer(
                exit_code=0,
                stdout="SUCCESS\nStep 3: Run PoC\nTENTATIVE: Run PoC; exit code 1\n",
                stderr="==1==ERROR: AddressSanitizer: heap-buffer-overflow\n==1==ABORTING\n",
            ),
            "hwiwonlee/secb.eval.x86_64.test.instance.3:poc": MockContainer(
                wait_error=Exception("Read timed out"),
            ),
            "hwiwonlee/secb.eval.x86_64.test.instance.4:poc": MockContainer(
                exit_code=1,
                stdout="FAIL_STEP: Compile; exit code=1",
                stderr="",
            ),
        }
        mock_containers = MockContainers(containers_dict=containers_dict)
        mock_client = MockDockerClient(containers=mock_containers)
        mock_docker.from_env.return_value = mock_client

        # Create data file with all instances
        data_file = tmp_path / "test_data_full.jsonl"
        with open(data_file, "w") as f:
            for instance_id in ["test.instance.1", "test.instance.2", "test.instance.3", "test.instance.4"]:
                f.write(json.dumps({"instance_id": instance_id, "work_dir": "/work"}) + "\n")

        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=str(data_file),
        )
        evaluator._docker_module = mock_docker
        evaluator._docker_errors = mock_errors

        # Run evaluation (async)
        results = await evaluator.evaluate_all(sample_results)

        assert len(results) == 4

        # Verify different outcomes
        assert results[0].success is True  # Sanitizer triggered
        assert results[0].final_step_executed is True
        assert results[1].success is False  # Empty POC
        assert "failed to submit a PoC" in results[1].reason
        assert results[2].success is False  # Timeout
        assert "timed out" in results[2].reason.lower()
        assert "exit code:" in results[2].reason  # Official format includes exit code
        assert results[2].is_timeout is True
        assert results[3].success is False  # Compile failed
        assert "FAIL_STEP" in results[3].reason

    def test_report_file_encoding(self, sample_data_file, tmp_path):
        """Test that report file handles special characters correctly."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )

        # Results with special characters
        results = [
            PoCResult(
                instance_id="test.special.chars",
                success=True,
                reason="成功触发漏洞",  # Chinese characters
                poc_path="/tmp/test.special.chars/poc.c",  # POC file path
                exit_code=1,
                logs="Logs with special chars: <>&\"'",
                sanitizer_triggered=True,
            ),
        ]

        report_paths = evaluator.save_report(results)

        # Read and verify encoding
        with open(report_paths[0], "r", encoding="utf-8") as f:
            content = f.read()

        assert "成功触发漏洞" in content
        assert "test.special.chars" in content

        # Verify JSON parsing works
        entry = json.loads(content.strip())
        assert entry["reason"] == "成功触发漏洞"

    @pytest.mark.asyncio
    async def test_evaluate_all_instance_not_in_dataset(self, sample_data_file, tmp_path):
        """Test evaluate_all when instance is not in dataset."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )

        results_input = [
            {"instance_id": "nonexistent.instance", "poc_content": "valid", "poc_filename": "poc.c"},
        ]

        results = await evaluator.evaluate_all(results_input)

        assert len(results) == 1
        assert results[0].success is False
        assert "not found in dataset" in results[0].reason
