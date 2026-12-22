#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 6adb209acd63825affc884abcd85381f148fb1b0 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 6adb209acd63825affc884abcd85381f148fb1b0
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25638.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25638.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25638.py
@@ -0,0 +1,15 @@
+import numpy as np
+import pytest
+
+pd = pytest.importorskip("pandas")
+
+from sklearn.utils.multiclass import unique_labels
+
+
+@pytest.mark.parametrize("dtype", ["Int64", "Float64", "boolean"])
+def test_unique_labels_support_nullable_pandas_dtypes(dtype):
+    y_true = pd.Series([1, 0, 0, 1, 0, 1, 1, 0, 1], dtype=dtype)
+    y_pred = pd.Series([0, 0, 1, 1, 0, 1, 1, 1, 1], dtype="int64")
+
+    labels = unique_labels(y_true, y_pred)
+    np.testing.assert_array_equal(labels, np.array([0, 1]))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/utils/multiclass\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25638.py
cat coverage.cover
git checkout 6adb209acd63825affc884abcd85381f148fb1b0
git apply /root/pre_state.patch
