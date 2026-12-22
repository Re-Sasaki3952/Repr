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
diff --git a/lib/matplotlib/widgets.py b/lib/matplotlib/widgets.py
--- a/lib/matplotlib/widgets.py
+++ b/lib/matplotlib/widgets.py
@@ -813,7 +813,10 @@ def _update_val_from_pos(self, pos):
             val = self._max_in_bounds(pos)
             self.set_max(val)
         if self._active_handle:
-            self._active_handle.set_xdata([val])
+            if self.orientation == "vertical":
+                self._active_handle.set_ydata([val])
+            else:
+                self._active_handle.set_xdata([val])
 
     def _update(self, event):
         """Update the slider position."""
@@ -836,11 +839,16 @@ def _update(self, event):
             return
 
         # determine which handle was grabbed
-        handle = self._handles[
-            np.argmin(
+        if self.orientation == "vertical":
+            handle_index = np.argmin(
+                np.abs([h.get_ydata()[0] - event.ydata for h in self._handles])
+            )
+        else:
+            handle_index = np.argmin(
                 np.abs([h.get_xdata()[0] - event.xdata for h in self._handles])
             )
-        ]
+        handle = self._handles[handle_index]
+
         # these checks ensure smooth behavior if the handles swap which one
         # has a higher value. i.e. if one is dragged over and past the other.
         if handle is not self._active_handle:
@@ -904,14 +912,22 @@ def set_val(self, val):
             xy[2] = .75, val[1]
             xy[3] = .75, val[0]
             xy[4] = .25, val[0]
+
+            self._handles[0].set_ydata([val[0]])
+            self._handles[1].set_ydata([val[1]])
         else:
             xy[0] = val[0], .25
             xy[1] = val[0], .75
             xy[2] = val[1], .75
             xy[3] = val[1], .25
             xy[4] = val[0], .25
+
+            self._handles[0].set_xdata([val[0]])
+            self._handles[1].set_xdata([val[1]])
+
         self.poly.xy = xy
         self.valtext.set_text(self._format(val))
+
         if self.drawon:
             self.ax.figure.canvas.draw_idle()
         self.val = val

EOF_114329324912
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
