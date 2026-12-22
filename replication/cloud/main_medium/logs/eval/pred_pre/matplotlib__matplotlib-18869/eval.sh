#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b7d05919865fc0c37a0164cf467d5d5513bd0ede >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b7d05919865fc0c37a0164cf467d5d5513bd0ede
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-18869.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-18869.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-18869.py
@@ -0,0 +1,12 @@
+import matplotlib as mpl
+
+
+def test_version_info_public_and_comparable():
+    version_info = mpl.version_info
+
+    # The public top-level version info should be directly comparable without
+    # reaching into the private matplotlib._version module.
+    if isinstance(version_info, tuple):
+        assert version_info >= (0, 0, 0)
+    else:
+        assert version_info >= "0.0.0"

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/__init__\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-18869.py
cat coverage.cover
git checkout b7d05919865fc0c37a0164cf467d5d5513bd0ede
git apply /root/pre_state.patch
