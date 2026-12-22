#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 515286e02be3e4c0ff2ef4addb34a53c4a676ee4 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 515286e02be3e4c0ff2ef4addb34a53c4a676ee4
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[dev]
git apply -v - <<'EOF_114329324912'
diff --git a/seaborn/axisgrid.py b/seaborn/axisgrid.py
--- a/seaborn/axisgrid.py
+++ b/seaborn/axisgrid.py
@@ -1472,8 +1472,8 @@ def map_diag(self, func, **kwargs):
                 for ax in diag_axes[1:]:
                     share_axis(diag_axes[0], ax, "y")
 
-            self.diag_vars = np.array(diag_vars, np.object_)
-            self.diag_axes = np.array(diag_axes, np.object_)
+            self.diag_vars = diag_vars
+            self.diag_axes = diag_axes
 
         if "hue" not in signature(func).parameters:
             return self._map_diag_iter_hue(func, **kwargs)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_mwaskom__seaborn-3407.py b/tests/test_repro_agent_mwaskom__seaborn-3407.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_mwaskom__seaborn-3407.py
@@ -0,0 +1,20 @@
+import numpy as np
+import pandas as pd
+
+from seaborn import axisgrid as ag
+
+
+def test_pairplot_multiindex_columns():
+    # MultiIndex columns should be handled like regular column labels.
+    # This used to raise a KeyError inside PairGrid.map_diag().
+    df = pd.DataFrame(
+        np.random.RandomState(0).rand(100, 4),
+        columns=pd.MultiIndex.from_tuples(
+            [("A", "1"), ("A", "2"), ("B", "1"), ("B", "2")]
+        ),
+    )
+
+    g = ag.pairplot(df)
+
+    assert g.axes.shape == (4, 4)
+    assert len(g.diag_axes) == 4

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(seaborn/axisgrid\.py)' -m pytest --no-header -rA tests/test_repro_agent_mwaskom__seaborn-3407.py
cat coverage.cover
git checkout 515286e02be3e4c0ff2ef4addb34a53c4a676ee4
git apply /root/pre_state.patch
