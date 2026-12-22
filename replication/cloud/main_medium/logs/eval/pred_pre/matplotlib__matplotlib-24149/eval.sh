#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD af39f1edffcd828f05cfdd04f2e59506bb4a27bc >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff af39f1edffcd828f05cfdd04f2e59506bb4a27bc
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24149.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24149.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24149.py
@@ -0,0 +1,13 @@
+import numpy as np
+import matplotlib.pyplot as plt
+
+
+def test_bar_all_nan_x_does_not_raise():
+    fig, ax = plt.subplots()
+
+    bars = ax.bar([np.nan], [np.nan])
+
+    assert len(bars) == 1
+    rect = bars[0]
+    assert np.isnan(rect.get_x())
+    assert np.isnan(rect.get_height())

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/axes/_axes\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24149.py
cat coverage.cover
git checkout af39f1edffcd828f05cfdd04f2e59506bb4a27bc
git apply /root/pre_state.patch
