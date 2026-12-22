#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 863e49066ca4d61c9adfe62aca3bf21b90e1af8c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 863e49066ca4d61c9adfe62aca3bf21b90e1af8c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/xarray/core/concat.py b/xarray/core/concat.py
--- a/xarray/core/concat.py
+++ b/xarray/core/concat.py
@@ -312,15 +312,9 @@ def _dataset_concat(
         to_merge = {var: [] for var in variables_to_merge}
 
         for ds in datasets:
-            absent_merge_vars = variables_to_merge - set(ds.variables)
-            if absent_merge_vars:
-                raise ValueError(
-                    "variables %r are present in some datasets but not others. "
-                    % absent_merge_vars
-                )
-
             for var in variables_to_merge:
-                to_merge[var].append(ds.variables[var])
+                if var in ds:
+                    to_merge[var].append(ds.variables[var])
 
         for var in variables_to_merge:
             result_vars[var] = unique_variable(

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/xarray/tests/test_repro_agent_pydata__xarray-3364.py b/xarray/tests/test_repro_agent_pydata__xarray-3364.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/xarray/tests/test_repro_agent_pydata__xarray-3364.py
@@ -0,0 +1,18 @@
+import numpy as np
+
+from xarray import DataArray, Dataset, concat
+
+from . import assert_identical
+
+
+def test_concat_missing_variable_is_filled_with_nan():
+    ds1 = Dataset({"foo": 1.5})
+    ds2 = Dataset()
+
+    dim = DataArray([0, 1], dims="y", name="y")
+
+    expected = Dataset({"foo": ("y", [1.5, np.nan])}, coords={"y": [0, 1]})
+
+    actual = concat([ds1, ds2], dim)
+
+    assert_identical(expected, actual)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(xarray/core/concat\.py)' -m pytest --no-header -rA  -p no:cacheprovider xarray/tests/test_repro_agent_pydata__xarray-3364.py
cat coverage.cover
git checkout 863e49066ca4d61c9adfe62aca3bf21b90e1af8c
git apply /root/pre_state.patch
