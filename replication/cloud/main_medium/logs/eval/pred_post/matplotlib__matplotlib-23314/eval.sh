#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 97fc1154992f64cfb2f86321155a7404efeb2d8a >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 97fc1154992f64cfb2f86321155a7404efeb2d8a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/mpl_toolkits/mplot3d/axes3d.py b/lib/mpl_toolkits/mplot3d/axes3d.py
--- a/lib/mpl_toolkits/mplot3d/axes3d.py
+++ b/lib/mpl_toolkits/mplot3d/axes3d.py
@@ -387,6 +387,8 @@ def apply_aspect(self, position=None):
 
     @martist.allow_rasterization
     def draw(self, renderer):
+        if not self.get_visible():
+            return
         self._unstale_viewLim()
 
         # draw the background patch

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23314.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23314.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23314.py
@@ -0,0 +1,34 @@
+import matplotlib.pyplot as plt
+from matplotlib.testing.decorators import check_figures_equal
+
+
+@check_figures_equal(extensions=["png"])
+def test_set_visible_false_hides_3d_axes(fig_test, fig_ref):
+    # Two 3D subplots with simple content so the axes are definitely drawn.
+    ax1_test = fig_test.add_subplot(1, 2, 1, projection="3d")
+    ax2_test = fig_test.add_subplot(1, 2, 2, projection="3d")
+
+    ax1_test.scatter([1], [1], [1], c="C0")
+    ax2_test.scatter([1], [1], [1], c="C1")
+    ax1_test.set_visible(False)
+
+    for ax in (ax1_test, ax2_test):
+        ax.set_xlim(0, 2)
+        ax.set_ylim(0, 2)
+        ax.set_zlim(0, 2)
+        ax.view_init(elev=20, azim=30)
+
+    # Reference: the left subplot is completely absent.
+    ax1_ref = fig_ref.add_subplot(1, 2, 1, projection="3d")
+    ax2_ref = fig_ref.add_subplot(1, 2, 2, projection="3d")
+
+    ax2_ref.scatter([1], [1], [1], c="C1")
+    fig_ref.delaxes(ax1_ref)
+
+    ax2_ref.set_xlim(0, 2)
+    ax2_ref.set_ylim(0, 2)
+    ax2_ref.set_zlim(0, 2)
+    ax2_ref.view_init(elev=20, azim=30)
+
+    fig_test.canvas.draw()
+    fig_ref.canvas.draw()

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/mpl_toolkits/mplot3d/axes3d\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23314.py
cat coverage.cover
git checkout 97fc1154992f64cfb2f86321155a7404efeb2d8a
git apply /root/pre_state.patch
