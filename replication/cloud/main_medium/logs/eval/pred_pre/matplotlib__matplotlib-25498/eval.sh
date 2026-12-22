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
