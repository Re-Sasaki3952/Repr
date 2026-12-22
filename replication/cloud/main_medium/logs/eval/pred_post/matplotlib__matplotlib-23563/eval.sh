#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 149a0398b391cfc4eddb5e659f50b3c66f32ea65 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 149a0398b391cfc4eddb5e659f50b3c66f32ea65
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/mpl_toolkits/mplot3d/art3d.py b/lib/mpl_toolkits/mplot3d/art3d.py
--- a/lib/mpl_toolkits/mplot3d/art3d.py
+++ b/lib/mpl_toolkits/mplot3d/art3d.py
@@ -171,6 +171,7 @@ def __init__(self, xs, ys, zs, *args, **kwargs):
     def set_3d_properties(self, zs=0, zdir='z'):
         xs = self.get_xdata()
         ys = self.get_ydata()
+        zs = cbook._to_unmasked_float_array(zs).ravel()
         zs = np.broadcast_to(zs, len(xs))
         self._verts3d = juggle_axes(xs, ys, zs, zdir)
         self.stale = True

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23563.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23563.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23563.py
@@ -0,0 +1,31 @@
+import numpy as np
+import pytest
+
+import matplotlib.pyplot as plt
+from matplotlib.lines import Line2D
+from mpl_toolkits.mplot3d import art3d
+
+
+def test_line3d_partial_conversion_does_not_break_later_draws():
+    fig = plt.figure()
+    ax = fig.add_subplot(projection="3d")
+
+    # Create a 2D line, add it to the 3D axes, then intentionally fail while
+    # converting it in-place to Line3D. This exercises the code path where the
+    # object can be left in a partially converted state.
+    line = Line2D([0, 1], [0, 1])
+    ax.add_line(line)
+
+    with pytest.raises(
+        ValueError,
+        match="input operand has more dimensions than allowed by the axis remapping",
+    ):
+        art3d.line_2d_to_3d(line, zs=np.array([[0, 1]]))
+
+    # A subsequent valid 3D plot should still render cleanly.
+    ax.plot([0, 1], [1, 0], [0, 1])
+
+    try:
+        fig.canvas.draw()
+    finally:
+        plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/mpl_toolkits/mplot3d/art3d\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23563.py
cat coverage.cover
git checkout 149a0398b391cfc4eddb5e659f50b3c66f32ea65
git apply /root/pre_state.patch
