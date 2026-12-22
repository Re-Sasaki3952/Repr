#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7eafdd8af3c523c1c77b027d378fb337dd489f18 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7eafdd8af3c523c1c77b027d378fb337dd489f18
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/figure.py b/lib/matplotlib/figure.py
--- a/lib/matplotlib/figure.py
+++ b/lib/matplotlib/figure.py
@@ -931,6 +931,7 @@ def _break_share_link(ax, grouper):
         self._axobservers.process("_axes_change_event", self)
         self.stale = True
         self._localaxes.remove(ax)
+        self.canvas.release_mouse(ax)
 
         # Break link between any shared axes
         for name in ax._axis_names:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25433.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25433.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25433.py
@@ -0,0 +1,68 @@
+from unittest import mock
+
+from matplotlib.backend_bases import MouseEvent
+import matplotlib.pyplot as plt
+import matplotlib.widgets as widgets
+
+
+def test_range_slider_on_changed_rebuilds_widgets_without_blocking_button():
+    fig = plt.figure()
+    button_clicked = mock.Mock()
+    state = {}
+
+    def add_elements():
+        slider_ax = plt.axes([0.1, 0.45, 0.8, 0.1])
+        slider = widgets.RangeSlider(
+            slider_ax, "Test", valmin=1, valmax=10, valinit=(1, 10)
+        )
+        slider.on_changed(on_changed)
+
+        button_ax = plt.axes([0.1, 0.30, 0.8, 0.1])
+        button = widgets.Button(button_ax, "Test")
+        button.on_clicked(button_clicked)
+
+        state["slider"] = slider
+        state["button"] = button
+
+    def on_changed(values):
+        plt.clf()
+        add_elements()
+        plt.draw()
+
+    try:
+        add_elements()
+        fig.canvas.draw()
+
+        # Start dragging the RangeSlider; the motion event is what triggers
+        # RangeSlider.on_changed, which clears and rebuilds the figure.
+        slider = state["slider"]
+        xpress, ypress = slider.ax.transData.transform((2, 0.5))
+        MouseEvent(
+            "button_press_event", fig.canvas, xpress, ypress, button=1
+        )._process()
+
+        xmove, ymove = slider.ax.transData.transform((3, 0.5))
+        MouseEvent(
+            "motion_notify_event", fig.canvas, xmove, ymove, button=1
+        )._process()
+
+        # Immediately click the newly recreated button while the original slider
+        # drag is still active. Before the bug is fixed, the stale mouse grab
+        # prevents the button from receiving the click.
+        button = state["button"]
+        xbutton, ybutton = button.ax.transAxes.transform((0.5, 0.5))
+        MouseEvent(
+            "button_press_event", fig.canvas, xbutton, ybutton, button=1
+        )._process()
+        MouseEvent(
+            "button_release_event", fig.canvas, xbutton, ybutton, button=1
+        )._process()
+
+        # Finish the original slider drag.
+        MouseEvent(
+            "button_release_event", fig.canvas, xpress, ypress, button=1
+        )._process()
+
+        button_clicked.assert_called_once()
+    finally:
+        plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/figure\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25433.py
cat coverage.cover
git checkout 7eafdd8af3c523c1c77b027d378fb337dd489f18
git apply /root/pre_state.patch
