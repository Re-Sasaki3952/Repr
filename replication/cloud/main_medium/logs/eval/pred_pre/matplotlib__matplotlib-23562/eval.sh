#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 29a86636a9c45ab5ac4d80ac76eaee497f460dce >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 29a86636a9c45ab5ac4d80ac76eaee497f460dce
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23562.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23562.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23562.py
@@ -0,0 +1,19 @@
+import matplotlib.pyplot as plt
+import numpy as np
+
+
+def test_poly3dcollection_get_facecolors_before_draw():
+    y, x = np.ogrid[1:10:100j, 1:10:100j]
+    z2 = np.cos(x) ** 3 - np.sin(y) ** 2
+
+    fig = plt.figure()
+    try:
+        ax = fig.add_subplot(111, projection="3d")
+        surf = ax.plot_surface(x, y, z2, cmap="hot")
+
+        # This should work immediately, without requiring a draw/projection
+        # pass to initialize the 2D facecolor cache.
+        facecolors = surf.get_facecolors()
+        assert facecolors.size > 0
+    finally:
+        plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/mpl_toolkits/mplot3d/art3d\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23562.py
cat coverage.cover
git checkout 29a86636a9c45ab5ac4d80ac76eaee497f460dce
git apply /root/pre_state.patch
