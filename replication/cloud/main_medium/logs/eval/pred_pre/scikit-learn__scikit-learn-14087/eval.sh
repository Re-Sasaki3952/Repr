#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a5743ed36fbd3fbc8e351bdab16561fbfca7dfa1 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a5743ed36fbd3fbc8e351bdab16561fbfca7dfa1
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14087.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14087.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14087.py
@@ -0,0 +1,26 @@
+import numpy as np
+
+from sklearn.linear_model import LogisticRegressionCV
+
+
+def test_logistic_regression_cv_refit_false_binary_auto_multi_class():
+    rng = np.random.RandomState(29)
+    X = rng.normal(size=(1000, 3))
+    beta = rng.normal(size=3)
+    intercept = rng.normal()
+
+    y = np.sign(intercept + X @ beta)
+    y[y == 0] = 1  # Ensure a strictly binary target.
+
+    clf = LogisticRegressionCV(
+        cv=5,
+        solver="saga",
+        tol=1e-2,
+        refit=False,
+        random_state=0,
+    )
+    clf.fit(X, y)
+
+    assert clf.C_.shape == (1,)
+    assert clf.coef_.shape == (1, X.shape[1])
+    assert clf.intercept_.shape == (1,)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/linear_model/logistic\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14087.py
cat coverage.cover
git checkout a5743ed36fbd3fbc8e351bdab16561fbfca7dfa1
git apply /root/pre_state.patch
