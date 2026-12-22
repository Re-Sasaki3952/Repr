#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 73394f2b11321e03a5df199ec0196f27a728b0b0 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 73394f2b11321e03a5df199ec0196f27a728b0b0
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25442.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25442.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25442.py
@@ -0,0 +1,22 @@
+import matplotlib
+
+matplotlib.use("Agg")
+
+import matplotlib.pyplot as plt
+
+
+def test_annotation_draggable_release_after_remove():
+    fig, ax = plt.subplots()
+    ann = ax.annotate("test", (0.5, 0.5))
+
+    draggable = ann.draggable(True)
+
+    # Detach the annotation from its figure, leaving the draggable helper stale.
+    ann.remove()
+    assert ann.figure is None
+
+    # The cleanup path should safely no-op even though the artist has been removed.
+    draggable.got_artist = True
+    draggable.on_release(None)
+
+    plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/offsetbox\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25442.py
cat coverage.cover
git checkout 73394f2b11321e03a5df199ec0196f27a728b0b0
git apply /root/pre_state.patch
