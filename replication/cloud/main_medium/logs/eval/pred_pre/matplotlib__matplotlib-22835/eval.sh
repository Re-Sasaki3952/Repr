#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD c33557d120eefe3148ebfcf2e758ff2357966000 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff c33557d120eefe3148ebfcf2e758ff2357966000
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-22835.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-22835.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-22835.py
@@ -0,0 +1,27 @@
+import numpy as np
+import matplotlib as mpl
+
+mpl.use("Agg")
+
+import matplotlib.pyplot as plt
+from matplotlib.backend_bases import MouseEvent
+
+
+def test_format_cursor_data_boundarynorm_does_not_crash():
+    fig, ax = plt.subplots()
+
+    norm = mpl.colors.BoundaryNorm(np.linspace(-4, 4, 5), 256)
+    im = ax.imshow(np.arange(100).reshape(10, 10), cmap="RdBu_r", norm=norm)
+
+    # Pick a point inside the image so get_cursor_data returns a scalar.
+    xdisp, ydisp = ax.transData.transform([4, 4])
+    event = MouseEvent("motion_notify_event", fig.canvas, xdisp, ydisp)
+
+    data = im.get_cursor_data(event)
+    assert data is not None
+
+    # This used to raise ValueError("BoundaryNorm is not invertible").
+    formatted = im.format_cursor_data(data)
+    assert isinstance(formatted, str)
+
+    plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/artist\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-22835.py
cat coverage.cover
git checkout c33557d120eefe3148ebfcf2e758ff2357966000
git apply /root/pre_state.patch
