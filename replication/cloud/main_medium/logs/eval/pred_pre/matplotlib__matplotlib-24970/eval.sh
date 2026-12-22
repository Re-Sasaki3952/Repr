#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a3011dfd1aaa2487cce8aa7369475533133ef777 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a3011dfd1aaa2487cce8aa7369475533133ef777
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24970.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24970.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24970.py
@@ -0,0 +1,13 @@
+import warnings
+
+import numpy as np
+import matplotlib.pyplot as plt
+
+
+def test_get_cmap_empty_uint8_array_no_deprecation_warning():
+    with warnings.catch_warnings(record=True) as caught_warnings:
+        warnings.simplefilter("always")
+        result = plt.get_cmap()(np.empty((0,), dtype=np.uint8))
+
+    assert caught_warnings == []
+    assert result.shape == (0, 4)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/colors\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24970.py
cat coverage.cover
git checkout a3011dfd1aaa2487cce8aa7369475533133ef777
git apply /root/pre_state.patch
