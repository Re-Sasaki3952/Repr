#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f6a781f77f5ddf1204c60ca7c544809407d4a807 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f6a781f77f5ddf1204c60ca7c544809407d4a807
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/mpl_toolkits/axes_grid1/axes_grid.py b/lib/mpl_toolkits/axes_grid1/axes_grid.py
--- a/lib/mpl_toolkits/axes_grid1/axes_grid.py
+++ b/lib/mpl_toolkits/axes_grid1/axes_grid.py
@@ -1,5 +1,6 @@
 from numbers import Number
 import functools
+from types import MethodType
 
 import numpy as np
 
@@ -7,14 +8,20 @@
 from matplotlib.gridspec import SubplotSpec
 
 from .axes_divider import Size, SubplotDivider, Divider
-from .mpl_axes import Axes
+from .mpl_axes import Axes, SimpleAxisArtist
 
 
 def _tick_only(ax, bottom_on, left_on):
     bottom_off = not bottom_on
     left_off = not left_on
-    ax.axis["bottom"].toggle(ticklabels=bottom_off, label=bottom_off)
-    ax.axis["left"].toggle(ticklabels=left_off, label=left_off)
+    if isinstance(ax.axis, MethodType):
+        bottom = SimpleAxisArtist(ax.xaxis, 1, ax.spines["bottom"])
+        left = SimpleAxisArtist(ax.yaxis, 1, ax.spines["left"])
+    else:
+        bottom = ax.axis["bottom"]
+        left = ax.axis["left"]
+    bottom.toggle(ticklabels=bottom_off, label=bottom_off)
+    left.toggle(ticklabels=left_off, label=left_off)
 
 
 class CbarAxesBase:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26020.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26020.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26020.py
@@ -0,0 +1,19 @@
+import matplotlib.pyplot as plt
+from matplotlib.axes import Axes as MatplotlibAxes
+
+from mpl_toolkits.axes_grid1 import AxesGrid
+
+
+def test_axesgrid_with_non_default_axes_class():
+    fig = plt.figure()
+
+    # Use Matplotlib's standard Axes class rather than mpl_toolkits.axes_grid1.mpl_axes.Axes.
+    # This exercises the bug where Grid.set_label_mode() unconditionally assumes
+    # ax.axis is dict-like and subscriptable.
+    axes_class = (MatplotlibAxes, {})
+
+    grid = AxesGrid(fig, 111, nrows_ncols=(1, 1), axes_class=axes_class)
+
+    assert isinstance(grid[0], MatplotlibAxes)
+    fig.canvas.draw()
+    plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/mpl_toolkits/axes_grid1/axes_grid\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26020.py
cat coverage.cover
git checkout f6a781f77f5ddf1204c60ca7c544809407d4a807
git apply /root/pre_state.patch
