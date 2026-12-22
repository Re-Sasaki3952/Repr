#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4db04923a754b6a2defa1b172f55d492b85d165e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4db04923a754b6a2defa1b172f55d492b85d165e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25500.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25500.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25500.py
@@ -0,0 +1,24 @@
+import numpy as np
+from numpy.testing import assert_allclose, assert_array_equal
+
+from sklearn import config_context
+from sklearn.calibration import CalibratedClassifierCV
+from sklearn.linear_model import SGDClassifier
+
+
+def test_calibrated_classifier_cv_isotonic_with_pandas_output():
+    X = np.arange(90).reshape(30, -1)
+    y = np.arange(30) % 2
+
+    with config_context(transform_output="pandas"):
+        clf = CalibratedClassifierCV(
+            SGDClassifier(random_state=0), method="isotonic"
+        )
+        clf.fit(X, y)
+        proba = clf.predict_proba(X)
+        y_pred = clf.predict(X)
+
+    assert isinstance(proba, np.ndarray)
+    assert proba.shape == (30, 2)
+    assert_allclose(proba.sum(axis=1), np.ones(30))
+    assert_array_equal(y_pred, np.argmax(proba, axis=1))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/isotonic\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25500.py
cat coverage.cover
git checkout 4db04923a754b6a2defa1b172f55d492b85d165e
git apply /root/pre_state.patch
