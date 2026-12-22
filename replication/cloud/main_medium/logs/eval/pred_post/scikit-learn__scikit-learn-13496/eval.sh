#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3aefc834dce72e850bff48689bea3c7dff5f3fad >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3aefc834dce72e850bff48689bea3c7dff5f3fad
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/ensemble/iforest.py b/sklearn/ensemble/iforest.py
--- a/sklearn/ensemble/iforest.py
+++ b/sklearn/ensemble/iforest.py
@@ -120,6 +120,12 @@ class IsolationForest(BaseBagging, OutlierMixin):
     verbose : int, optional (default=0)
         Controls the verbosity of the tree building process.
 
+    warm_start : bool, optional (default=False)
+        When set to ``True``, reuse the solution of the previous call to fit
+        and add more estimators to the ensemble, otherwise, just fit a whole
+        new forest. See :term:`the Glossary <warm_start>`.
+
+        .. versionadded:: 0.21
 
     Attributes
     ----------
@@ -173,7 +179,8 @@ def __init__(self,
                  n_jobs=None,
                  behaviour='old',
                  random_state=None,
-                 verbose=0):
+                 verbose=0,
+                 warm_start=False):
         super().__init__(
             base_estimator=ExtraTreeRegressor(
                 max_features=1,
@@ -185,6 +192,7 @@ def __init__(self,
             n_estimators=n_estimators,
             max_samples=max_samples,
             max_features=max_features,
+            warm_start=warm_start,
             n_jobs=n_jobs,
             random_state=random_state,
             verbose=verbose)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13496.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13496.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13496.py
@@ -0,0 +1,65 @@
+"""
+Regression test for sklearn.ensemble.IsolationForest warm_start exposure.
+"""
+
+import numpy as np
+from numpy.testing import assert_allclose, assert_array_equal
+
+from sklearn.ensemble import IsolationForest
+
+
+def test_isolation_forest_warm_start():
+    X = np.array(
+        [
+            [0.0, 0.0],
+            [0.1, 0.2],
+            [0.2, 0.1],
+            [1.0, 1.0],
+            [1.1, 0.9],
+            [3.0, 3.0],
+        ],
+        dtype=np.float64,
+    )
+    X_test = np.array(
+        [
+            [0.05, 0.05],
+            [1.0, 1.05],
+            [2.5, 2.5],
+        ],
+        dtype=np.float64,
+    )
+
+    clf = IsolationForest(
+        n_estimators=5,
+        warm_start=True,
+        random_state=0,
+        behaviour="new",
+        contamination=0.1,
+    )
+
+    # Public API should expose warm_start and forward it to the base class.
+    assert clf.warm_start is True
+
+    clf.fit(X)
+    first_estimators = list(clf.estimators_)
+
+    clf.set_params(n_estimators=10)
+    clf.fit(X)
+
+    # Warm-start must keep the original estimators and add new ones.
+    assert len(clf.estimators_) == 10
+    assert all(e1 is e2 for e1, e2 in zip(first_estimators, clf.estimators_[:5]))
+
+    # The final warm-started model should match a freshly fitted model with
+    # the same random_state and final number of estimators.
+    fresh = IsolationForest(
+        n_estimators=10,
+        warm_start=False,
+        random_state=0,
+        behaviour="new",
+        contamination=0.1,
+    )
+    fresh.fit(X)
+
+    assert_allclose(clf.decision_function(X_test), fresh.decision_function(X_test))
+    assert_array_equal(clf.predict(X_test), fresh.predict(X_test))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/ensemble/iforest\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13496.py
cat coverage.cover
git checkout 3aefc834dce72e850bff48689bea3c7dff5f3fad
git apply /root/pre_state.patch
