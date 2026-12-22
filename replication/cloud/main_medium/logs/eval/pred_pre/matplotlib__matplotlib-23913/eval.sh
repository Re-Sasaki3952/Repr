#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 5c4595267ccd3daf78f5fd05693b7ecbcd575c1e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 5c4595267ccd3daf78f5fd05693b7ecbcd575c1e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23913.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23913.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23913.py
@@ -0,0 +1,14 @@
+import matplotlib
+matplotlib.use("Agg")
+
+import matplotlib.pyplot as plt
+
+
+def test_legend_draggable_keyword():
+    fig, ax = plt.subplots()
+    try:
+        ax.plot([0, 1], [0, 1], label="line")
+        legend = ax.legend(draggable=True)
+        assert legend.get_draggable() is True
+    finally:
+        plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/legend\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23913.py
cat coverage.cover
git checkout 5c4595267ccd3daf78f5fd05693b7ecbcd575c1e
git apply /root/pre_state.patch
