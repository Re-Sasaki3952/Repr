#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 269c0b94b4fcf8b1135011c1556eac29dc09de15 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 269c0b94b4fcf8b1135011c1556eac29dc09de15
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/backends/backend_ps.py b/lib/matplotlib/backends/backend_ps.py
--- a/lib/matplotlib/backends/backend_ps.py
+++ b/lib/matplotlib/backends/backend_ps.py
@@ -665,8 +665,9 @@ def draw_text(self, gc, x, y, s, prop, angle, ismath=False, mtext=None):
                 curr_stream[1].append(
                     (item.x, item.ft_object.get_glyph_name(item.glyph_idx))
                 )
-            # append the last entry
-            stream.append(curr_stream)
+            # append the last entry if exists
+            if curr_stream:
+                stream.append(curr_stream)
 
         self.set_color(*gc.get_rgb())
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23964.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23964.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23964.py
@@ -0,0 +1,16 @@
+import io
+
+from matplotlib.figure import Figure
+
+
+def test_ps_backend_multiline_empty_line_epsilon():
+    fig = Figure()
+    ax = fig.add_subplot(111)
+    ax.annotate("\nLower label", xy=(0, 0))
+
+    buf = io.BytesIO()
+    fig.savefig(buf, format="eps")
+
+    data = buf.getvalue()
+    assert data.startswith(b"%!PS")
+    assert len(data) > 0

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/backends/backend_ps\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23964.py
cat coverage.cover
git checkout 269c0b94b4fcf8b1135011c1556eac29dc09de15
git apply /root/pre_state.patch
