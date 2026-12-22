#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 2051e30b9b596e944524ccb787ed20f9f5be93e3 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 2051e30b9b596e944524ccb787ed20f9f5be93e3
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/src/_pytest/logging.py b/src/_pytest/logging.py
--- a/src/_pytest/logging.py
+++ b/src/_pytest/logging.py
@@ -15,7 +15,7 @@
 from _pytest.config import create_terminal_writer
 from _pytest.pathlib import Path
 
-DEFAULT_LOG_FORMAT = "%(filename)-25s %(lineno)4d %(levelname)-8s %(message)s"
+DEFAULT_LOG_FORMAT = "%(levelname)-8s %(name)s:%(filename)s:%(lineno)d %(message)s"
 DEFAULT_LOG_DATE_FORMAT = "%H:%M:%S"
 
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-5227.py b/testing/test_repro_agent_pytest-dev__pytest-5227.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-5227.py
@@ -0,0 +1,25 @@
+import logging
+
+import py.io
+
+from _pytest.logging import ColoredLevelFormatter, DEFAULT_LOG_FORMAT
+
+
+def test_default_log_format_includes_logger_name():
+    record = logging.LogRecord(
+        name="django.db.backends",
+        level=logging.INFO,
+        pathname="dummypath",
+        lineno=10,
+        msg="Test Message",
+        args=(),
+        exc_info=None,
+    )
+
+    tw = py.io.TerminalWriter()
+    tw.hasmarkup = False
+    formatter = ColoredLevelFormatter(tw, DEFAULT_LOG_FORMAT)
+
+    output = formatter.format(record)
+
+    assert output == "INFO     django.db.backends:dummypath:10 Test Message"

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/logging\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-5227.py
cat coverage.cover
git checkout 2051e30b9b596e944524ccb787ed20f9f5be93e3
git apply /root/pre_state.patch
