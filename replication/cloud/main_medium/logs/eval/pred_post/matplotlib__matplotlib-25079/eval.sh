#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 66f7956984cbfc3647e867c6e5fde889a89c64ef >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 66f7956984cbfc3647e867c6e5fde889a89c64ef
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/colors.py b/lib/matplotlib/colors.py
--- a/lib/matplotlib/colors.py
+++ b/lib/matplotlib/colors.py
@@ -1362,8 +1362,12 @@ def inverse(self, value):
 
     def autoscale(self, A):
         """Set *vmin*, *vmax* to min, max of *A*."""
-        self.vmin = self.vmax = None
-        self.autoscale_None(A)
+        with self.callbacks.blocked():
+            # Pause callbacks while we are updating so we only get
+            # a single update signal at the end
+            self.vmin = self.vmax = None
+            self.autoscale_None(A)
+        self._changed()
 
     def autoscale_None(self, A):
         """If vmin or vmax are not set, use the min/max of *A* to set them."""

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25079.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25079.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25079.py
@@ -0,0 +1,25 @@
+import numpy as np
+
+import matplotlib.pyplot as plt
+from matplotlib.colors import LogNorm
+
+
+def test_colorbar_set_norm_after_creation_autoscale_and_draw():
+    fig, ax = plt.subplots(layout="constrained")
+
+    # Use positive data with exact bounds so autoscaling is deterministic.
+    img = np.linspace(1, 5, 25 * 25).reshape(25, 25)
+
+    pcm = ax.pcolormesh(img)
+    cbar = fig.colorbar(pcm, ax=ax)
+
+    # Reassign the norm after the colorbar already exists, then autoscale.
+    pcm.set_norm(LogNorm(vmin=1, vmax=5))
+    pcm.autoscale()
+
+    # Force the redraw path that used to fail with "Invalid vmin or vmax".
+    fig.canvas.draw()
+
+    assert cbar.ax.yaxis.get_scale() == "log"
+    assert np.isclose(cbar.norm.vmin, 1)
+    assert np.isclose(cbar.norm.vmax, 5)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/colors\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25079.py
cat coverage.cover
git checkout 66f7956984cbfc3647e867c6e5fde889a89c64ef
git apply /root/pre_state.patch
