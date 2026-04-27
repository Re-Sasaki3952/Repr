"""
Tests for extract_test_output_from_log in src.environment_service
"""
import pytest
import json
from pathlib import Path
from src.environment_service import EnvironmentService


# Sample exec_spec.json for testing
SAMPLE_EXEC_SPEC = {
    "instance_id": "astropy__astropy-12907",
    "test_command": "pytest --no-header -rA --tb=no -p no:cacheprovider astropy/tests/test_repro_agent_astropy__astropy-12907.py",
    "repo": "astropy/astropy",
    "version": "4.3",
}

# Sample eval.sh content (relevant lines only)
SAMPLE_EVAL_SH = """#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d16bfe05a744909de4b27f5875fe0d4ed41ce607 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d16bfe05a744909de4b27f5875fe0d4ed41ce607
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test] --verbose
git apply -v - <<'EOF_114329324912'
diff --git a/astropy/tests/test_repro_agent_astropy__astropy-12907.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/astropy/tests/test_repro_agent_astropy__astropy-12907.py
@@ -0,0 +1,57 @@
+'Test for the separability matrix bug with nested CompoundModels.'
+...
EOF_114329324912
pytest --no-header -rA --tb=no -p no:cacheprovider astropy/tests/test_repro_agent_astropy__astropy-12907.py
git checkout d16bfe05a744909de4b27f5875fe0d4ed41ce607
git apply /root/pre_state.patch
"""

# Sample test_output.txt content (abbreviated - first 3 lines + start + output + end)
SAMPLE_TEST_OUTPUT_START = """+ source /opt/miniconda3/bin/activate
+ conda activate testbed
+ cd /testbed
...
"""

SAMPLE_TEST_OUTPUT = (
    "Applied patch astropy/tests/test_repro_agent_astropy__astropy-12907.py cleanly.\n"
    "<frozen importlib._bootstrap>:228: RuntimeWarning: numpy.ndarray size changed, may indicate binary incompatibility. Expected 80 from C header, got 96 from PyObject\n"
    "============================= test session starts ==============================\n"
    "collected 1 item\n"
    "\n"
    "astropy/tests/test_repro_agent_astropy__astropy-12907.py F               [100%]\n"
    "\n"
    "=========================== short test summary info ============================\n"
    "FAILED astropy/tests/test_repro_agent_astropy__astropy-12907.py::test_nested_compound_model_separability\n"
    "============================== 1 failed in 0.50s ==============================\n"
)

SAMPLE_TEST_OUTPUT_END = (
    "+ git checkout d16bfe05a744909de4b27f5875fe0d4ed41ce607\n"
    "Note: switching to 'd16bfe05a744909de4b27f5875fe0d4ed41ce607'."
)

FULL_SAMPLE_OUTPUT = (
    SAMPLE_TEST_OUTPUT_START
    + "+ pytest --no-header -rA --tb=no -p no:cacheprovider astropy/tests/test_repro_agent_astropy__astropy-12907.py\n"
    + SAMPLE_TEST_OUTPUT
    + SAMPLE_TEST_OUTPUT_END
)


class TestExtractTestOutputFromLog:
    """Test suite for extract_test_output_from_log function."""

    def test_extracts_clean_pytest_output(self, tmp_path):
        """Should extract only the pytest output between start and end markers."""
        # Create test fixture files
        log_dir = tmp_path / "astropy__astropy-12907"
        log_dir.mkdir()

        exec_spec_path = log_dir / "exec_spec.json"
        exec_spec_path.write_text(json.dumps(SAMPLE_EXEC_SPEC))

        eval_sh_path = log_dir / "eval.sh"
        eval_sh_path.write_text(SAMPLE_EVAL_SH)

        test_output_path = log_dir / "test_output.txt"
        test_output_path.write_text(FULL_SAMPLE_OUTPUT)

        # Call the function
        env_service = EnvironmentService()
        result = env_service.extract_test_output_from_log(str(test_output_path))

        # Verify result contains only pytest output
        assert "test session starts" in result
        assert "collected 1 item" in result
        assert "FAILED" in result
        assert "test_nested_compound_model_separability" in result
        assert "1 failed in 0.50s" in result

    def test_excludes_commands_and_git_output(self, tmp_path):
        """Should exclude xtrace command lines and git checkout output."""
        log_dir = tmp_path / "astropy__astropy-12907"
        log_dir.mkdir()

        exec_spec_path = log_dir / "exec_spec.json"
        exec_spec_path.write_text(json.dumps(SAMPLE_EXEC_SPEC))

        eval_sh_path = log_dir / "eval.sh"
        eval_sh_path.write_text(SAMPLE_EVAL_SH)

        test_output_path = log_dir / "test_output.txt"
        test_output_path.write_text(FULL_SAMPLE_OUTPUT)

        env_service = EnvironmentService()
        result = env_service.extract_test_output_from_log(str(test_output_path))

        # Should NOT contain xtrace command lines
        assert "+ source /opt/miniconda3" not in result
        assert "+ conda activate" not in result
        assert "+ git checkout" not in result
        # Should NOT contain git checkout output
        assert "switching to" not in result

    def test_returns_empty_when_markers_not_found(self, tmp_path):
        """Should return empty string when start or end marker not found."""
        log_dir = tmp_path / "astropy__astropy-12907"
        log_dir.mkdir()

        exec_spec_path = log_dir / "exec_spec.json"
        exec_spec_path.write_text(json.dumps(SAMPLE_EXEC_SPEC))

        eval_sh_path = log_dir / "eval.sh"
        eval_sh_path.write_text("#!/bin/bash\nset -uxo pipefail\n")

        test_output_path = log_dir / "test_output.txt"
        test_output_path.write_text("some output without markers")

        env_service = EnvironmentService()
        result = env_service.extract_test_output_from_log(str(test_output_path))

        assert result == ""

    def test_handles_missing_exec_spec_json(self, tmp_path):
        """Should return empty string when exec_spec.json is missing."""
        log_dir = tmp_path / "astropy__astropy-12907"
        log_dir.mkdir()

        eval_sh_path = log_dir / "eval.sh"
        eval_sh_path.write_text(SAMPLE_EVAL_SH)

        test_output_path = log_dir / "test_output.txt"
        test_output_path.write_text(FULL_SAMPLE_OUTPUT)

        env_service = EnvironmentService()
        result = env_service.extract_test_output_from_log(str(test_output_path))

        assert result == ""

    def test_handles_missing_eval_sh(self, tmp_path):
        """Should return empty string when eval.sh is missing."""
        log_dir = tmp_path / "astropy__astropy-12907"
        log_dir.mkdir()

        exec_spec_path = log_dir / "exec_spec.json"
        exec_spec_path.write_text(json.dumps(SAMPLE_EXEC_SPEC))

        test_output_path = log_dir / "test_output.txt"
        test_output_path.write_text(FULL_SAMPLE_OUTPUT)

        env_service = EnvironmentService()
        result = env_service.extract_test_output_from_log(str(test_output_path))

        assert result == ""

    def test_handles_multiline_pythonwarnings_command(self, tmp_path):
        """Should handle multi-line xtrace output when PYTHONWARNINGS is split across two lines."""
        # exec_spec.json with PYTHONWARNINGS command (sympy uses this pattern)
        exec_spec = {
            "instance_id": "sympy__sympy-16281",
            "test_command": "PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-16281.py",
            "repo": "sympy/sympy",
            "version": "1.0",
        }

        # eval.sh with the same command (end_marker is git checkout after test)
        eval_sh = """#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git apply -v - <<'EOF_114329324912'
...
EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-16281.py
git checkout 41490b75f3621408e0468b0e7b6dc409601fc6ff
git apply /root/pre_state.patch
"""

        # test_output.txt with xtrace splitting the command across two lines
        # (bash outputs env var assignment on one line, then the actual command on next)
        test_output = (
            "+ source /opt/miniconda3/bin/activate\n"
            "+ conda activate testbed\n"
            "+ cd /testbed\n"
            "+ PYTHONWARNINGS=ignore::UserWarning,ignore::SyntaxWarning\n"  # env var line (quotes stripped by bash)
            "+ bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-16281.py\n"  # actual command line
            "============================= test process starts ==============================\n"
            "executable:         /opt/miniconda3/envs/testbed/bin/python  (3.9.25-final-0) [CPython]\n"
            "sympy/polys/tests/test_repro_agent_sympy__sympy-16281.py[1] \n"
            "test_pretty_product_no_extra_bottom_row ok                                  [OK]\n"
            "================== tests finished: 1 passed, in 0.01 seconds ===================\n"
            "+ git checkout 41490b75f3621408e0468b0e7b6dc409601fc6ff\n"
        )

        log_dir = tmp_path / "sympy__sympy-16281"
        log_dir.mkdir()

        exec_spec_path = log_dir / "exec_spec.json"
        exec_spec_path.write_text(json.dumps(exec_spec))

        eval_sh_path = log_dir / "eval.sh"
        eval_sh_path.write_text(eval_sh)

        test_output_path = log_dir / "test_output.txt"
        test_output_path.write_text(test_output)

        env_service = EnvironmentService()
        result = env_service.extract_test_output_from_log(str(test_output_path))

        # Should extract clean pytest output, not empty string
        assert "test process starts" in result
        assert "test_pretty_product_no_extra_bottom_row ok" in result
        assert "tests finished: 1 passed" in result
        # Should NOT contain xtrace lines
        assert "+ PYTHONWARNINGS" not in result
        assert "+ bin/test" not in result
        assert "+ git checkout" not in result
