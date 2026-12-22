#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 98dc1f4ea18738492e074e9e51ddfed5cd30ab94 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 98dc1f4ea18738492e074e9e51ddfed5cd30ab94
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/xarray/core/formatting.py b/xarray/core/formatting.py
--- a/xarray/core/formatting.py
+++ b/xarray/core/formatting.py
@@ -261,6 +261,8 @@ def inline_variable_array_repr(var, max_width):
         return inline_dask_repr(var.data)
     elif isinstance(var._data, sparse_array_type):
         return inline_sparse_repr(var.data)
+    elif hasattr(var._data, "_repr_inline_"):
+        return var._data._repr_inline_(max_width)
     elif hasattr(var._data, "__array_function__"):
         return maybe_truncate(repr(var._data).replace("\n", " "), max_width)
     else:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/xarray/tests/test_repro_agent_pydata__xarray-4248.py b/xarray/tests/test_repro_agent_pydata__xarray-4248.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/xarray/tests/test_repro_agent_pydata__xarray-4248.py
@@ -0,0 +1,23 @@
+import numpy as np
+import pytest
+import xarray as xr
+
+pint = pytest.importorskip("pint")
+unit_registry = pint.UnitRegistry(force_ndarray=True)
+
+# Use custom units so the expected unit strings are stable across pint versions.
+unit_registry.define("widget = [length]")
+unit_registry.define("gizmo = [length]")
+
+
+def test_dataset_repr_shows_units_in_overview():
+    ds = xr.Dataset(
+        data_vars={"rainfall": ("x", np.arange(3) * unit_registry.widget)},
+        coords={"y": ("x", np.arange(3) * unit_registry.gizmo)},
+    )
+
+    with xr.set_options(display_width=200):
+        r = repr(ds)
+
+    assert f"rainfall, in {str(unit_registry.widget)}" in r
+    assert f"y, in {str(unit_registry.gizmo)}" in r

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(xarray/core/formatting\.py)' -m pytest --no-header -rA  -p no:cacheprovider xarray/tests/test_repro_agent_pydata__xarray-4248.py
cat coverage.cover
git checkout 98dc1f4ea18738492e074e9e51ddfed5cd30ab94
git apply /root/pre_state.patch
