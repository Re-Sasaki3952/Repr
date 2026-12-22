#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 0f5a013e2cf43562deec3b879458e59a73853813 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 0f5a013e2cf43562deec3b879458e59a73853813
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[dev]
git apply -v - <<'EOF_114329324912'
diff --git a/seaborn/_stats/regression.py b/seaborn/_stats/regression.py
--- a/seaborn/_stats/regression.py
+++ b/seaborn/_stats/regression.py
@@ -38,7 +38,10 @@ def _fit_predict(self, data):
 
     def __call__(self, data, groupby, orient, scales):
 
-        return groupby.apply(data, self._fit_predict)
+        return (
+            groupby
+            .apply(data.dropna(subset=["x", "y"]), self._fit_predict)
+        )
 
 
 @dataclass

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_mwaskom__seaborn-3010.py b/tests/test_repro_agent_mwaskom__seaborn-3010.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_mwaskom__seaborn-3010.py
@@ -0,0 +1,23 @@
+import pandas as pd
+from numpy.testing import assert_allclose, assert_array_equal
+
+from seaborn._core.groupby import GroupBy
+from seaborn._stats.regression import PolyFit
+
+
+def test_polyfit_ignores_missing_values():
+    # The grouping variable is intentionally absent so PolyFit runs through
+    # the "no effective grouper" path used by the existing regression tests.
+    data = pd.DataFrame(
+        {"x": [1, 2, 3, None, 4], "y": [1, 2, 3, 4, 5]}
+    )
+    groupby = GroupBy(["group"])
+
+    clean = data.dropna(subset=["x", "y"])
+
+    expected = PolyFit(order=1, gridsize=50)(clean[["x", "y"]], groupby, "x", {})
+    result = PolyFit(order=1, gridsize=50)(data[["x", "y"]], groupby, "x", {})
+
+    assert list(result.columns) == ["x", "y"]
+    assert_array_equal(result["x"], expected["x"])
+    assert_allclose(result["y"], expected["y"])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(seaborn/_stats/regression\.py)' -m pytest --no-header -rA tests/test_repro_agent_mwaskom__seaborn-3010.py
cat coverage.cover
git checkout 0f5a013e2cf43562deec3b879458e59a73853813
git apply /root/pre_state.patch
