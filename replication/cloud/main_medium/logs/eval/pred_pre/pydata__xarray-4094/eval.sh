#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a64cf2d5476e7bbda099b34c40b7be1880dbd39a >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a64cf2d5476e7bbda099b34c40b7be1880dbd39a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/xarray/tests/test_repro_agent_pydata__xarray-4094.py b/xarray/tests/test_repro_agent_pydata__xarray-4094.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/xarray/tests/test_repro_agent_pydata__xarray-4094.py
@@ -0,0 +1,12 @@
+import numpy as np
+import xarray as xr
+
+
+def test_to_unstacked_dataset_single_dim_variables_roundtrip():
+    arr = xr.DataArray(np.arange(3), coords=[("x", [0, 1, 2])])
+    ds = xr.Dataset({"a": arr, "b": arr})
+
+    stacked = ds.to_stacked_array("y", sample_dims=["x"])
+    unstacked = stacked.to_unstacked_dataset("y")
+
+    xr.testing.assert_identical(ds, unstacked)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(xarray/core/dataarray\.py)' -m pytest --no-header -rA  -p no:cacheprovider xarray/tests/test_repro_agent_pydata__xarray-4094.py
cat coverage.cover
git checkout a64cf2d5476e7bbda099b34c40b7be1880dbd39a
git apply /root/pre_state.patch
