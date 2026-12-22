#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 78bf53caacbb5ce0dc7aa73f07a74c99f1ed919b >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 78bf53caacbb5ce0dc7aa73f07a74c99f1ed919b
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/colorbar.py b/lib/matplotlib/colorbar.py
--- a/lib/matplotlib/colorbar.py
+++ b/lib/matplotlib/colorbar.py
@@ -301,11 +301,6 @@ def __init__(self, ax, mappable=None, *, cmap=None,
         if mappable is None:
             mappable = cm.ScalarMappable(norm=norm, cmap=cmap)
 
-        # Ensure the given mappable's norm has appropriate vmin and vmax
-        # set even if mappable.draw has not yet been called.
-        if mappable.get_array() is not None:
-            mappable.autoscale_None()
-
         self.mappable = mappable
         cmap = mappable.cmap
         norm = mappable.norm
@@ -1101,7 +1096,10 @@ def _process_values(self):
             b = np.hstack((b, b[-1] + 1))
 
         # transform from 0-1 to vmin-vmax:
+        if self.mappable.get_array() is not None:
+            self.mappable.autoscale_None()
         if not self.norm.scaled():
+            # If we still aren't scaled after autoscaling, use 0, 1 as default
             self.norm.vmin = 0
             self.norm.vmax = 1
         self.norm.vmin, self.norm.vmax = mtransforms.nonsingular(

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25498.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25498.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25498.py
@@ -0,0 +1,27 @@
+import numpy as np
+
+import matplotlib.pyplot as plt
+from matplotlib.colors import LogNorm
+
+
+def test_colorbar_updates_after_replacing_norm_with_fresh_lognorm():
+    # Use strictly positive data so LogNorm is valid.
+    img = np.array([[1.0, 10.0],
+                    [100.0, 1000.0]])
+
+    fig, ax = plt.subplots()
+    im = ax.imshow(img, cmap="gray")
+    cbar = fig.colorbar(im, ax=ax)
+
+    # Replace the mappable norm with a fresh, unscaled LogNorm.
+    im.set_norm(LogNorm())
+
+    # The colorbar should update cleanly on redraw without any manual
+    # brute-force update call.
+    fig.canvas.draw()
+
+    assert cbar.ax.yaxis.get_scale() == "log"
+    assert np.isclose(cbar.vmin, img.min())
+    assert np.isclose(cbar.vmax, img.max())
+
+    plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/colorbar\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25498.py
cat coverage.cover
git checkout 78bf53caacbb5ce0dc7aa73f07a74c99f1ed919b
git apply /root/pre_state.patch
