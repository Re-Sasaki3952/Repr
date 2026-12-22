#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 0a4204fd7555cfedd43f43017c94d24ef48244a5 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 0a4204fd7555cfedd43f43017c94d24ef48244a5
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/pylint/config/config_initialization.py b/pylint/config/config_initialization.py
--- a/pylint/config/config_initialization.py
+++ b/pylint/config/config_initialization.py
@@ -81,8 +81,7 @@ def _config_initialization(
             unrecognized_options.append(opt[1:])
     if unrecognized_options:
         msg = ", ".join(unrecognized_options)
-        linter.add_message("unrecognized-option", line=0, args=msg)
-        raise _UnrecognizedOptionError(options=unrecognized_options)
+        linter._arg_parser.error(f"Unrecognized option found: {msg}")
 
     # Set the current module to configuration as we don't know where
     # the --load-plugins key is coming from

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_pylint-dev__pylint-6506.py b/tests/test_repro_agent_pylint-dev__pylint-6506.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_pylint-dev__pylint-6506.py
@@ -0,0 +1,22 @@
+import sys
+
+import pytest
+
+from pylint import run_pylint
+
+
+def test_run_pylint_unrecognized_short_option_exits_without_traceback(
+    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str], tmp_path
+) -> None:
+    """Passing an unknown short option should exit cleanly without a traceback."""
+    monkeypatch.chdir(tmp_path)
+    monkeypatch.setattr(sys, "argv", ["pylint", "-Q"])
+
+    with pytest.raises(SystemExit) as excinfo:
+        run_pylint()
+
+    captured = capsys.readouterr()
+
+    assert excinfo.value.code == 32
+    assert "Unrecognized option found: Q" in captured.out
+    assert "Traceback" not in captured.err

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(pylint/config/config_initialization\.py)' -m pytest --no-header -rA  -p no:cacheprovider tests/test_repro_agent_pylint-dev__pylint-6506.py
cat coverage.cover
git checkout 0a4204fd7555cfedd43f43017c94d24ef48244a5
git apply /root/pre_state.patch
