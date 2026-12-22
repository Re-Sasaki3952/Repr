#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3b5abf76597ce6aff76192869f92647c1b5259e7 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3b5abf76597ce6aff76192869f92647c1b5259e7
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10949.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10949.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10949.py
@@ -0,0 +1,22 @@
+"""Regression test for warn_on_dtype with pandas DataFrame."""
+
+import numpy as np
+import pytest
+
+from sklearn.exceptions import DataConversionWarning
+from sklearn.utils import check_array
+from sklearn.utils.testing import SkipTest
+
+
+def test_check_array_warn_on_dtype_with_pandas_dataframe():
+    try:
+        import pandas as pd
+    except ImportError:
+        raise SkipTest("Pandas not found")
+
+    df = pd.DataFrame([[1, 2, 3], [2, 3, 4]], dtype=object)
+
+    with pytest.warns(DataConversionWarning):
+        checked = check_array(df, warn_on_dtype=True)
+
+    assert checked.dtype == np.float64

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/utils/validation\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10949.py
cat coverage.cover
git checkout 3b5abf76597ce6aff76192869f92647c1b5259e7
git apply /root/pre_state.patch
