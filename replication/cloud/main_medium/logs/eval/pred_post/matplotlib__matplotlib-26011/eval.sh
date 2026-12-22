#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 00afcc0c6d4d2e4390338127f05b8f4fdb4e7087 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 00afcc0c6d4d2e4390338127f05b8f4fdb4e7087
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/axis.py b/lib/matplotlib/axis.py
--- a/lib/matplotlib/axis.py
+++ b/lib/matplotlib/axis.py
@@ -1241,11 +1241,13 @@ def _set_lim(self, v0, v1, *, emit=True, auto):
             self.axes.callbacks.process(f"{name}lim_changed", self.axes)
             # Call all of the other axes that are shared with this one
             for other in self._get_shared_axes():
-                if other is not self.axes:
-                    other._axis_map[name]._set_lim(
-                        v0, v1, emit=False, auto=auto)
-                    if other.figure != self.figure:
-                        other.figure.canvas.draw_idle()
+                if other is self.axes:
+                    continue
+                other._axis_map[name]._set_lim(v0, v1, emit=False, auto=auto)
+                if emit:
+                    other.callbacks.process(f"{name}lim_changed", other)
+                if other.figure != self.figure:
+                    other.figure.canvas.draw_idle()
 
         self.stale = True
         return v0, v1

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26011.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26011.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26011.py
@@ -0,0 +1,13 @@
+import matplotlib.pyplot as plt
+
+
+def test_xlim_changed_emitted_on_shared_axis():
+    fig, (ax1, ax2) = plt.subplots(2, 1, sharex=True)
+
+    calls = []
+    ax2.callbacks.connect("xlim_changed", lambda axes: calls.append(axes))
+
+    ax1.set_xlim(0, 1)
+
+    assert ax2.get_xlim() == ax1.get_xlim()
+    assert calls == [ax2]

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/axis\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26011.py
cat coverage.cover
git checkout 00afcc0c6d4d2e4390338127f05b8f4fdb4e7087
git apply /root/pre_state.patch
