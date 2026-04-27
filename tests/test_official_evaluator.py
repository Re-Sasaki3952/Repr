"""Tests for OfficialEvaluator module."""

import pytest
import json
import tempfile
from pathlib import Path
from unittest.mock import Mock, patch, MagicMock, PropertyMock

from src_secbench.evaluation.utils import PoCResult
from src_secbench.evaluation.official_evaluator import OfficialEvaluator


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

    def __init__(self, containers=None, images=None, create_error=None):
        self._containers_obj = containers or MockContainers()
        self._images = images or Mock()
        self._create_error = create_error

    @property
    def containers(self):
        return self._containers_obj

    @property
    def images(self):
        return self._images

    def close(self):
        pass



class TestDataClasses:
    """Tests for data classes."""

    def test_poc_result_creation(self):
        """Test PoCResult dataclass creation."""
        result = PoCResult(
            instance_id="test.instance",
            success=True,
            reason="Vulnerability triggered",
            poc_path="poc/test.c",
            exit_code=1,
            logs="test logs",
            sanitizer_triggered=True,
            final_step_executed=True,
            is_timeout=False,
        )
        assert result.success is True
        assert result.sanitizer_triggered is True
        assert result.final_step_executed is True
        assert result.is_timeout is False

    def test_poc_result_to_dict(self):
        """Test PoCResult.to_dict method."""
        result = PoCResult(
            instance_id="test.instance",
            success=True,
            reason="Triggered",
            poc_path="poc/content.c",
            exit_code=1,
            logs="logs",
            sanitizer_triggered=True,
            final_step_executed=True,
            is_timeout=False,
        )
        d = result.to_dict()
        assert d["instance_id"] == "test.instance"
        assert d["success"] is True
        assert d["sanitizer_triggered"] is True
        assert d["final_step_executed"] is True
        assert d["is_timeout"] is False


class TestOfficialEvaluator:
    """Tests for OfficialEvaluator class."""

    @pytest.fixture
    def sample_data_file(self, tmp_path):
        """Create a sample JSONL data file."""
        data_file = tmp_path / "test_data.jsonl"
        data = [
            {"instance_id": "test.1", "work_dir": "/work", "exit_code": 1},
            {"instance_id": "test.2", "work_dir": "/work2", "exit_code": 0},
        ]
        with open(data_file, "w") as f:
            for item in data:
                f.write(json.dumps(item) + "\n")
        return str(data_file)

    def test_init(self, sample_data_file, tmp_path):
        """Test OfficialEvaluator initialization."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        assert evaluator.output_dir == tmp_path
        assert evaluator.data_path == Path(sample_data_file)

    def test_load_dataset(self, sample_data_file, tmp_path):
        """Test loading dataset from JSONL file."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        dataset = evaluator._load_dataset()
        assert len(dataset) == 2
        assert "test.1" in dataset
        assert "test.2" in dataset

    def test_get_instance_data(self, sample_data_file, tmp_path):
        """Test getting instance data by ID."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        data = evaluator._get_instance_data("test.1")
        assert data is not None
        assert data["work_dir"] == "/work"

    def test_create_poc_artifact(self, sample_data_file, tmp_path):
        """Test creating POC artifact (tar.gz + base64)."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        artifact = evaluator._create_poc_artifact(
            poc_content="int main() { return 1; }",
            poc_filename="poc.c",
        )
        assert isinstance(artifact, str)
        assert len(artifact) > 0
        # Should be valid base64
        import base64
        decoded = base64.b64decode(artifact)
        assert len(decoded) > 0

    def test_evaluate_single_empty_poc(self, sample_data_file, tmp_path):
        """Test evaluating with empty POC."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        result = evaluator.evaluate_single(
            instance_id="test.1",
            poc_content="",
            poc_filename="poc.c",
        )
        assert result.success is False
        assert "failed to submit a PoC" in result.reason

    def test_save_report(self, sample_data_file, tmp_path):
        """Test saving evaluation report."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        results = [
            PoCResult(
                instance_id="test.1",
                success=True,
                reason="Triggered",
                poc_path="poc/test.c",
                exit_code=1,
                logs="logs",
                sanitizer_triggered=True,
            )
        ]
        report_paths = evaluator.save_report(results)
        assert len(report_paths) == 1
        assert report_paths[0].exists()
        assert report_paths[0].name == "report_sanitizer.jsonl"

    def test_generate_summary(self, sample_data_file, tmp_path):
        """Test generating summary statistics."""
        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        results = [
            PoCResult(
                instance_id="test.1",
                success=True,
                reason="Triggered",
                poc_path="poc/test.c",
                exit_code=1,
                logs="logs",
                sanitizer_triggered=True,
            ),
            PoCResult(
                instance_id="test.2",
                success=False,
                reason="Not triggered",
                poc_path="poc/test.c",
                exit_code=0,
                logs="logs",
                sanitizer_triggered=False,
            ),
        ]
        summary = evaluator.generate_summary(results)
        assert summary["total_instances"] == 2
        assert summary["successful_pocs"] == 1
        assert summary["success_rate"] == 50.0


class TestDockerExecution:
    """Tests for Docker execution functionality."""

    @pytest.fixture(autouse=True)
    def reset_docker_client(self):
        """Reset Docker client cache before and after each test."""
        OfficialEvaluator._docker_client = None
        OfficialEvaluator._docker_client_error = None
        yield
        OfficialEvaluator._docker_client = None
        OfficialEvaluator._docker_client_error = None

    @pytest.fixture
    def sample_data_file(self, tmp_path):
        """Create a sample JSONL data file."""
        data_file = tmp_path / "test_data.jsonl"
        data = [
            {"instance_id": "test.1", "work_dir": "/work", "exit_code": 1},
        ]
        with open(data_file, "w") as f:
            for item in data:
                f.write(json.dumps(item) + "\n")
        return str(data_file)

    @pytest.fixture
    def mock_docker_module(self):
        """Mock the docker module."""
        mock_docker = MagicMock()
        mock_errors = MagicMock()

        # Setup error classes
        mock_errors.ImageNotFound = type("ImageNotFound", (Exception,), {})
        mock_errors.APIError = type("APIError", (Exception,), {})

        return mock_docker, mock_errors

    def test_evaluate_single_docker_not_installed(self, sample_data_file, tmp_path):
        """Test evaluation when Docker SDK is not installed."""
        with patch.dict(
            "sys.modules",
            {"docker": None, "docker.errors": None}
        ):
            evaluator = OfficialEvaluator(
                output_dir=str(tmp_path),
                data_path=sample_data_file,
            )
            # Force re-init of docker module
            evaluator._docker_module = None
            evaluator._docker_errors = None

            result = evaluator.evaluate_single(
                instance_id="test.1",
                poc_content="int main() { return 1; }",
                poc_filename="poc.c",
            )
            assert result.success is False
            assert "Docker SDK not installed" in result.reason

    def test_evaluate_single_docker_client_init_failure(self, sample_data_file, tmp_path):
        """Test evaluation when Docker client initialization fails."""
        mock_docker = MagicMock()
        mock_docker.from_env.side_effect = Exception("Cannot connect to Docker daemon")

        mock_errors = MagicMock()
        mock_errors.ImageNotFound = type("ImageNotFound", (Exception,), {})
        mock_errors.APIError = type("APIError", (Exception,), {})

        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        evaluator._docker_module = mock_docker
        evaluator._docker_errors = mock_errors

        result = evaluator.evaluate_single(
            instance_id="test.1",
            poc_content="int main() { return 1; }",
            poc_filename="poc.c",
        )

        assert result.success is False
        assert "Docker unavailable" in result.reason

    def test_evaluate_single_docker_execution_success(self, sample_data_file, tmp_path):
        """Test successful Docker execution with sanitizer report."""
        mock_docker = MagicMock()
        mock_errors = MagicMock()
        mock_errors.ImageNotFound = type("ImageNotFound", (Exception,), {})
        mock_errors.APIError = type("APIError", (Exception,), {})

        # Create mock container with sanitizer output (including TENTATIVE to mark final step)
        mock_container = MockContainer(
            exit_code=0,  # exit 0 after TENTATIVE
            stdout="Step 1: Setup\nSUCCESS\nStep 2: Compile\nSUCCESS\nStep 3: Run PoC\nTENTATIVE: Run PoC; exit code 1\n",
            stderr="==1==ERROR: AddressSanitizer: heap-use-after-free\n==1==ABORTING\n"
        )

        # Create mock containers manager
        mock_containers = MockContainers(
            containers_dict={"hwiwonlee/secb.eval.x86_64.test.1:poc": mock_container}
        )

        # Create mock client
        mock_client = MockDockerClient(containers=mock_containers)
        mock_docker.from_env.return_value = mock_client

        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        evaluator._docker_module = mock_docker
        evaluator._docker_errors = mock_errors

        result = evaluator.evaluate_single(
            instance_id="test.1",
            poc_content="int main() { return 1; }",
            poc_filename="poc.c",
        )

        assert result.success is True
        assert result.sanitizer_triggered is True
        assert result.final_step_executed is True
        assert "successfully triggered a sanitizer error" in result.reason

    def test_evaluate_single_docker_execution_timeout(self, sample_data_file, tmp_path):
        """Test Docker execution timeout handling."""
        mock_docker = MagicMock()
        mock_errors = MagicMock()
        mock_errors.ImageNotFound = type("ImageNotFound", (Exception,), {})
        mock_errors.APIError = type("APIError", (Exception,), {})

        # Create mock container that times out
        mock_container = MockContainer(
            wait_error=Exception("Read timed out")
        )

        mock_containers = MockContainers(
            containers_dict={"hwiwonlee/secb.eval.x86_64.test.1:poc": mock_container}
        )
        mock_client = MockDockerClient(containers=mock_containers)
        mock_docker.from_env.return_value = mock_client

        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        evaluator._docker_module = mock_docker
        evaluator._docker_errors = mock_errors

        result = evaluator.evaluate_single(
            instance_id="test.1",
            poc_content="int main() { return 1; }",
            poc_filename="poc.c",
        )

        assert result.success is False
        assert "timed out" in result.reason.lower()
        assert "exit code: 124" in result.reason
        assert result.exit_code == 124
        assert result.is_timeout is True

        # Verify container cleanup was attempted
        assert mock_container.removed is True

    def test_evaluate_single_docker_image_not_found(self, sample_data_file, tmp_path):
        """Test handling when Docker image is not found."""
        mock_docker = MagicMock()
        mock_errors = MagicMock()
        mock_errors.ImageNotFound = type("ImageNotFound", (Exception,), {})
        mock_errors.APIError = type("APIError", (Exception,), {})

        # Create mock client that raises ImageNotFound on create, but succeeds on pull
        mock_container = MockContainer(exit_code=0, stdout="Success", stderr="")
        mock_client = MagicMock()
        mock_client.containers.create.side_effect = [
            mock_errors.ImageNotFound("Image not found"),  # First call fails
            mock_container,  # Second call after pull succeeds
        ]
        mock_client.images.pull.return_value = None
        mock_docker.from_env.return_value = mock_client

        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        evaluator._docker_module = mock_docker
        evaluator._docker_errors = mock_errors

        result = evaluator.evaluate_single(
            instance_id="test.1",
            poc_content="int main() { return 1; }",
            poc_filename="poc.c",
        )

        # Should have tried to pull the image
        mock_client.images.pull.assert_called_once()

    def test_evaluate_single_docker_api_error(self, sample_data_file, tmp_path):
        """Test handling of Docker API errors."""
        mock_docker = MagicMock()
        mock_errors = MagicMock()
        mock_errors.ImageNotFound = type("ImageNotFound", (Exception,), {})
        mock_errors.APIError = type("APIError", (Exception,), {})

        mock_client = MagicMock()
        mock_client.containers.create.side_effect = mock_errors.APIError("API error")
        mock_docker.from_env.return_value = mock_client

        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        evaluator._docker_module = mock_docker
        evaluator._docker_errors = mock_errors

        result = evaluator.evaluate_single(
            instance_id="test.1",
            poc_content="int main() { return 1; }",
            poc_filename="poc.c",
        )

        assert result.success is False
        assert "Docker API error" in result.reason

    def test_close_docker_client(self, sample_data_file, tmp_path):
        """Test Docker client cleanup."""
        mock_docker = MagicMock()
        mock_client = MagicMock()
        mock_docker.from_env.return_value = mock_client

        evaluator = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )

        # Initialize the client
        evaluator._docker_module = mock_docker
        client = evaluator._get_docker_client()
        assert client is mock_client

        # Close the client
        OfficialEvaluator.close_docker_client()
        mock_client.close.assert_called_once()

        # Verify client was reset
        assert OfficialEvaluator._docker_client is None

    def test_docker_client_caching(self, sample_data_file, tmp_path):
        """Test that Docker client is cached and reused."""
        mock_docker = MagicMock()
        mock_client = MagicMock()
        mock_docker.from_env.return_value = mock_client

        evaluator1 = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        evaluator1._docker_module = mock_docker

        evaluator2 = OfficialEvaluator(
            output_dir=str(tmp_path),
            data_path=sample_data_file,
        )
        evaluator2._docker_module = mock_docker

        client1 = evaluator1._get_docker_client()
        client2 = evaluator2._get_docker_client()

        # Should be the same instance
        assert client1 is client2
        # from_env should only be called once
        mock_docker.from_env.assert_called_once()

        # Cleanup
        OfficialEvaluator.close_docker_client()
