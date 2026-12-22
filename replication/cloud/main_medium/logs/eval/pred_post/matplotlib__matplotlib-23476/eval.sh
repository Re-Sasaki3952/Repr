#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 33a0599711d26dc2b79f851c6daed4947df7c167 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 33a0599711d26dc2b79f851c6daed4947df7c167
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/figure.py b/lib/matplotlib/figure.py
--- a/lib/matplotlib/figure.py
+++ b/lib/matplotlib/figure.py
@@ -3023,6 +3023,9 @@ def __getstate__(self):
         # Set cached renderer to None -- it can't be pickled.
         state["_cachedRenderer"] = None
 
+        # discard any changes to the dpi due to pixel ratio changes
+        state["_dpi"] = state.get('_original_dpi', state['_dpi'])
+
         # add version information to the state
         state['__mpl_version__'] = mpl.__version__
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23476.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23476.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23476.py
@@ -0,0 +1,38 @@
+from io import BytesIO
+import pickle
+from types import SimpleNamespace
+
+import matplotlib.pyplot as plt
+from matplotlib.backend_bases import FigureCanvasBase, FigureManagerBase
+
+
+def test_pickle_roundtrip_preserves_dpi_with_high_dpi_backend(monkeypatch):
+    # Start with a normal pyplot figure, then simulate a Retina / HiDPI canvas
+    # by applying a device pixel ratio of 2. This leaves the figure in the
+    # "already scaled" state that the bug mishandles during unpickling.
+    fig = plt.figure(dpi=100)
+    fig.canvas._set_device_pixel_ratio(2)
+    original_dpi = fig.dpi
+
+    class FakeHighDpiCanvas(FigureCanvasBase):
+        def __init__(self, figure):
+            super().__init__(figure=figure)
+            # Emulate the backend applying the device pixel ratio again when the
+            # figure is reattached during unpickling.
+            self._set_device_pixel_ratio(2)
+
+    def new_figure_manager_given_figure(num, figure):
+        return FigureManagerBase(FakeHighDpiCanvas(figure), num)
+
+    monkeypatch.setattr(
+        plt,
+        "_backend_mod",
+        SimpleNamespace(new_figure_manager_given_figure=new_figure_manager_given_figure),
+    )
+
+    for _ in range(3):
+        buffer = BytesIO()
+        pickle.dump(fig, buffer, protocol=pickle.HIGHEST_PROTOCOL)
+        buffer.seek(0)
+        fig = pickle.load(buffer)
+        assert fig.dpi == original_dpi

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/figure\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23476.py
cat coverage.cover
git checkout 33a0599711d26dc2b79f851c6daed4947df7c167
git apply /root/pre_state.patch
