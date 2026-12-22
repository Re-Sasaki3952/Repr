#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f670fe78795b18eb1118707721852209cd77ad51 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f670fe78795b18eb1118707721852209cd77ad51
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-22711.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-22711.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-22711.py
@@ -0,0 +1,30 @@
+import matplotlib.pyplot as plt
+import matplotlib.widgets as widgets
+from numpy.testing import assert_allclose
+
+
+def test_range_slider_valinit_horizontal_zero_width_regression():
+    # Reproduces the reported constructor-time failure in RangeSlider.set_val():
+    # initializing a horizontal RangeSlider with a zero-width interval used to
+    # hit `xy[4]` on a 4-vertex polygon and raise IndexError.
+    fig, ax = plt.subplots()
+    try:
+        slider = widgets.RangeSlider(
+            ax=ax,
+            label="Threshold",
+            valmin=0.0,
+            valmax=1.0,
+            orientation="horizontal",
+            valinit=[0.0, 0.0],
+        )
+
+        # After the fix, construction should succeed and preserve the requested
+        # initial range.
+        assert_allclose(slider.val, (0.0, 0.0))
+
+        # And the slider polygon should reflect the initialized bounds.
+        box = slider.poly.get_extents().transformed(ax.transAxes.inverted())
+        assert_allclose(box.get_points().flatten()[[0, 1, 2, 3]],
+                        [0.0, 0.25, 0.0, 0.75])
+    finally:
+        plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/widgets\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-22711.py
cat coverage.cover
git checkout f670fe78795b18eb1118707721852209cd77ad51
git apply /root/pre_state.patch
