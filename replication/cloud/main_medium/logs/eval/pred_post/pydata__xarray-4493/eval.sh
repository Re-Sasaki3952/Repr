#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a5f53e203c52a7605d5db799864046471115d04f >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a5f53e203c52a7605d5db799864046471115d04f
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/xarray/core/variable.py b/xarray/core/variable.py
--- a/xarray/core/variable.py
+++ b/xarray/core/variable.py
@@ -120,6 +120,16 @@ def as_variable(obj, name=None) -> "Union[Variable, IndexVariable]":
     if isinstance(obj, Variable):
         obj = obj.copy(deep=False)
     elif isinstance(obj, tuple):
+        if isinstance(obj[1], DataArray):
+            # TODO: change into TypeError
+            warnings.warn(
+                (
+                    "Using a DataArray object to construct a variable is"
+                    " ambiguous, please extract the data using the .data property."
+                    " This will raise a TypeError in 0.19.0."
+                ),
+                DeprecationWarning,
+            )
         try:
             obj = Variable(*obj)
         except (TypeError, ValueError) as error:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/xarray/tests/test_repro_agent_pydata__xarray-4493.py b/xarray/tests/test_repro_agent_pydata__xarray-4493.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/xarray/tests/test_repro_agent_pydata__xarray-4493.py
@@ -0,0 +1,25 @@
+import numpy as np
+import xarray as xr
+
+from . import assert_chunks_equal, requires_dask
+
+
+@requires_dask
+def test_dataset_update_preserves_chunked_dataarray():
+    import dask.array as da
+
+    foo = xr.DataArray(
+        np.random.RandomState(0).randn(3, 3), dims=("x", "y")
+    ).chunk()
+    ds = xr.Dataset({"foo": foo, "bar": ("x", [1, 2, 3])})
+
+    expected = ds["foo"][1:, :]
+
+    update_dict = {
+        "foo": (("x", "y"), ds["foo"][1:, :]),
+        "bar": ("x", ds["bar"][1:]),
+    }
+    ds.update(update_dict)
+
+    assert isinstance(ds["foo"].data, da.Array)
+    assert_chunks_equal(expected, ds["foo"])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(xarray/core/variable\.py)' -m pytest --no-header -rA  -p no:cacheprovider xarray/tests/test_repro_agent_pydata__xarray-4493.py
cat coverage.cover
git checkout a5f53e203c52a7605d5db799864046471115d04f
git apply /root/pre_state.patch
