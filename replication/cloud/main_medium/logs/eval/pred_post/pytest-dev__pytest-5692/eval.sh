#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 29e336bd9bf87eaef8e2683196ee1975f1ad4088 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 29e336bd9bf87eaef8e2683196ee1975f1ad4088
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/src/_pytest/junitxml.py b/src/_pytest/junitxml.py
--- a/src/_pytest/junitxml.py
+++ b/src/_pytest/junitxml.py
@@ -10,9 +10,11 @@
 """
 import functools
 import os
+import platform
 import re
 import sys
 import time
+from datetime import datetime
 
 import py
 
@@ -666,6 +668,8 @@ def pytest_sessionfinish(self):
             skipped=self.stats["skipped"],
             tests=numtests,
             time="%.3f" % suite_time_delta,
+            timestamp=datetime.fromtimestamp(self.suite_start_time).isoformat(),
+            hostname=platform.node(),
         )
         logfile.write(Junit.testsuites([suite_node]).unicode(indent=0))
         logfile.close()

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-5692.py b/testing/test_repro_agent_pytest-dev__pytest-5692.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-5692.py
@@ -0,0 +1,38 @@
+import re
+from xml.dom import minidom
+
+
+def runandparse(testdir, *args):
+    resultpath = testdir.tmpdir.join("junit.xml")
+    result = testdir.runpytest("--junitxml=%s" % resultpath, *args)
+    xmldoc = minidom.parse(str(resultpath))
+    return result, xmldoc
+
+
+def test_junitxml_includes_testsuite_hostname_and_timestamp(testdir):
+    testdir.makepyfile(
+        """
+        def test_pass():
+            pass
+        """
+    )
+
+    result, xmldoc = runandparse(testdir)
+    assert result.ret == 0
+
+    suite = xmldoc.getElementsByTagName("testsuite")[0]
+
+    hostname = suite.getAttribute("hostname")
+    timestamp = suite.getAttribute("timestamp")
+
+    assert hostname, "expected testsuite hostname attribute to be present and non-empty"
+    assert timestamp, "expected testsuite timestamp attribute to be present and non-empty"
+    assert re.fullmatch(
+        r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})?",
+        timestamp,
+    ), "expected timestamp to be ISO-8601-like"
+
+    assert suite.getAttribute("tests") == "1"
+    assert suite.getAttribute("failures") == "0"
+    assert suite.getAttribute("errors") == "0"
+    assert suite.getAttribute("skipped") == "0"

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/junitxml\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-5692.py
cat coverage.cover
git checkout 29e336bd9bf87eaef8e2683196ee1975f1ad4088
git apply /root/pre_state.patch
