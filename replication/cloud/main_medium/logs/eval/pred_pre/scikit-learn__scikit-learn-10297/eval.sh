#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b90661d6a46aa3619d3eec94d5281f5888add501 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b90661d6a46aa3619d3eec94d5281f5888add501
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10297.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10297.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10297.py
@@ -0,0 +1,25 @@
+import numpy as np
+
+from sklearn.linear_model.ridge import RidgeClassifierCV
+from sklearn.utils.testing import assert_equal
+
+
+def test_ridgeclassifiercv_store_cv_values():
+    # Regression test for RidgeClassifierCV(store_cv_values=True).
+    # The constructor should accept the flag and fitting with cv=None
+    # should populate cv_values_.
+    X = np.array([
+        [-2.0, -1.0],
+        [-1.0,  0.0],
+        [-1.5, -0.5],
+        [ 1.0,  1.0],
+        [ 2.0,  1.0],
+        [ 1.5,  0.5],
+    ])
+    y = np.array([0, 0, 0, 1, 1, 1])
+    alphas = [0.1, 1.0, 10.0]
+
+    clf = RidgeClassifierCV(alphas=alphas, store_cv_values=True)
+    clf.fit(X, y)
+
+    assert_equal(clf.cv_values_.shape, (X.shape[0], len(alphas)))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/linear_model/ridge\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10297.py
cat coverage.cover
git checkout b90661d6a46aa3619d3eec94d5281f5888add501
git apply /root/pre_state.patch
