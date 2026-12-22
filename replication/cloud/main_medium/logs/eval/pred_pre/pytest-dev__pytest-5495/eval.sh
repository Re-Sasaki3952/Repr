#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 1aefb24b37c30fba8fd79a744829ca16e252f340 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 1aefb24b37c30fba8fd79a744829ca16e252f340
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-5495.py b/testing/test_repro_agent_pytest-dev__pytest-5495.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-5495.py
@@ -0,0 +1,31 @@
+import _pytest.assertion as plugin
+
+
+def mock_config():
+    class Config:
+        verbose = False
+
+        def getoption(self, name):
+            if name == "verbose":
+                return self.verbose
+            raise KeyError("Not mocked out: %s" % name)
+
+    return Config()
+
+
+def callequal(left, right, verbose=False):
+    config = mock_config()
+    config.verbose = verbose
+    return plugin.pytest_assertrepr_compare(config, "==", left, right)
+
+
+def test_bytes_sequence_different_items():
+    lines = callequal(b"", b"42", verbose=2)
+    assert lines == [
+        "b'' == b'42'",
+        "Right contains 2 more items, first extra item: b'4'",
+        "Full diff:",
+        "- b''",
+        "+ b'42'",
+        "?   ++",
+    ]

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/assertion/util\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-5495.py
cat coverage.cover
git checkout 1aefb24b37c30fba8fd79a744829ca16e252f340
git apply /root/pre_state.patch
