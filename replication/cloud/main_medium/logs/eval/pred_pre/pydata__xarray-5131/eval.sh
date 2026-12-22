#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD e56905889c836c736152b11a7e6117a229715975 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff e56905889c836c736152b11a7e6117a229715975
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/xarray/tests/test_repro_agent_pydata__xarray-5131.py b/xarray/tests/test_repro_agent_pydata__xarray-5131.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/xarray/tests/test_repro_agent_pydata__xarray-5131.py
@@ -0,0 +1,14 @@
+import numpy as np
+import xarray as xr
+
+
+def test_dataset_groupby_repr_has_no_trailing_whitespace():
+    ds = xr.Dataset(
+        {"foo": (("x", "y"), np.random.rand(4, 3))},
+        coords={"x": [10, 20, 30, 40], "letters": ("x", list("abba"))},
+    )
+
+    assert str(ds.groupby("letters")) == (
+        "DatasetGroupBy, grouped over 'letters'\n"
+        "2 groups with labels 'a', 'b'."
+    )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(xarray/core/groupby\.py)' -m pytest --no-header -rA  -p no:cacheprovider xarray/tests/test_repro_agent_pydata__xarray-5131.py
cat coverage.cover
git checkout e56905889c836c736152b11a7e6117a229715975
git apply /root/pre_state.patch
