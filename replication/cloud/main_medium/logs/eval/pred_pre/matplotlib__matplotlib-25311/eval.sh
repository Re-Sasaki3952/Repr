#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 430fb1db88843300fb4baae3edc499bbfe073b0c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 430fb1db88843300fb4baae3edc499bbfe073b0c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25311.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25311.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25311.py
@@ -0,0 +1,27 @@
+import pickle
+
+import pytest
+from matplotlib.figure import Figure
+
+
+def test_pickle_draggable_legend():
+    backend_qtagg = pytest.importorskip("matplotlib.backends.backend_qtagg")
+    qt_compat = pytest.importorskip("matplotlib.backends.qt_compat")
+
+    # Create a Qt canvas explicitly so the figure carries a FigureCanvasQTAgg,
+    # which is the backend object that becomes reachable through the draggable
+    # legend helper in the reported bug.
+    qt_compat._create_qApp()
+    fig = Figure()
+    backend_qtagg.FigureCanvasQTAgg(fig)
+
+    ax = fig.add_subplot(111)
+    ax.plot([0, 1, 2, 3, 4], [40, 43, 45, 47, 48], label="speed")
+
+    leg = ax.legend()
+    leg.set_draggable(True)
+
+    loaded = pickle.loads(pickle.dumps(fig))
+
+    assert loaded.axes[0].get_legend() is not None
+    assert loaded.axes[0].get_legend().get_texts()[0].get_text() == "speed"

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/offsetbox\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-25311.py
cat coverage.cover
git checkout 430fb1db88843300fb4baae3edc499bbfe073b0c
git apply /root/pre_state.patch
