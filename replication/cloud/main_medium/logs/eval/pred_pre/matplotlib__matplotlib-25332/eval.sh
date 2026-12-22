#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 66ba515e671638971bd11a34cff12c107a437e0b >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 66ba515e671638971bd11a34cff12c107a437e0b
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25332.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25332.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25332.py
@@ -0,0 +1,33 @@
+from io import BytesIO
+import pickle
+
+import matplotlib.pyplot as plt
+
+
+def test_pickle_figure_with_aligned_labels():
+    fig, (ax1, ax2) = plt.subplots(2, 1)
+
+    time = [0, 1, 2, 3, 4]
+    speed = [40000, 4300, 4500, 4700, 4800]
+    acc = [10, 11, 12, 13, 14]
+
+    ax1.plot(time, speed)
+    ax1.set_ylabel("speed")
+    ax2.plot(time, acc)
+    ax2.set_ylabel("acc")
+
+    # This used to make the figure unpicklable because it populated
+    # weakref-backed alignment groups on the figure.
+    fig.align_labels()
+
+    buf = BytesIO()
+    pickle.dump(fig, buf, protocol=pickle.HIGHEST_PROTOCOL)
+    buf.seek(0)
+    loaded = pickle.load(buf)
+
+    assert len(loaded.axes) == 2
+    assert loaded.axes[0].get_ylabel() == "speed"
+    assert loaded.axes[1].get_ylabel() == "acc"
+
+    plt.close(fig)
+    plt.close(loaded)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/cbook\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25332.py
cat coverage.cover
git checkout 66ba515e671638971bd11a34cff12c107a437e0b
git apply /root/pre_state.patch
