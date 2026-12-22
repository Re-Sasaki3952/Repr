#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD df7dd8391148a873d157328a4f0328528a0c4ed9 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff df7dd8391148a873d157328a4f0328528a0c4ed9
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/neighbors/nca.py b/sklearn/neighbors/nca.py
--- a/sklearn/neighbors/nca.py
+++ b/sklearn/neighbors/nca.py
@@ -13,6 +13,7 @@
 import numpy as np
 import sys
 import time
+import numbers
 from scipy.optimize import minimize
 from ..utils.extmath import softmax
 from ..metrics import pairwise_distances
@@ -299,7 +300,8 @@ def _validate_params(self, X, y):
 
         # Check the preferred dimensionality of the projected space
         if self.n_components is not None:
-            check_scalar(self.n_components, 'n_components', int, 1)
+            check_scalar(
+                self.n_components, 'n_components', numbers.Integral, 1)
 
             if self.n_components > X.shape[1]:
                 raise ValueError('The preferred dimensionality of the '
@@ -318,9 +320,9 @@ def _validate_params(self, X, y):
                                  .format(X.shape[1],
                                          self.components_.shape[1]))
 
-        check_scalar(self.max_iter, 'max_iter', int, 1)
-        check_scalar(self.tol, 'tol', float, 0.)
-        check_scalar(self.verbose, 'verbose', int, 0)
+        check_scalar(self.max_iter, 'max_iter', numbers.Integral, 1)
+        check_scalar(self.tol, 'tol', numbers.Real, 0.)
+        check_scalar(self.verbose, 'verbose', numbers.Integral, 0)
 
         if self.callback is not None:
             if not callable(self.callback):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14092.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14092.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14092.py
@@ -0,0 +1,29 @@
+import numpy as np
+
+from sklearn.model_selection import GridSearchCV
+from sklearn.neighbors import KNeighborsClassifier, NeighborhoodComponentsAnalysis
+from sklearn.pipeline import Pipeline
+
+
+def test_gridsearchcv_with_nca_accepts_numpy_scalars():
+    # Regression test for overly strict scalar validation in NCA.
+    rng = np.random.RandomState(0)
+    X = np.vstack([rng.randn(10, 4) - 2.0, rng.randn(10, 4) + 2.0])
+    y = np.array([0] * 10 + [1] * 10)
+
+    pipe = Pipeline([
+        ("nca", NeighborhoodComponentsAnalysis(init="identity",
+                                               random_state=0,
+                                               max_iter=5)),
+        ("knn", KNeighborsClassifier()),
+    ])
+
+    param_grid = {
+        "nca__tol": [0.1, 1],          # integer should be accepted for tol
+        "nca__n_components": np.arange(1, 3),  # NumPy ints should be accepted
+    }
+
+    gs = GridSearchCV(pipe, param_grid=param_grid, error_score="raise", cv=2)
+    gs.fit(X, y)
+
+    assert gs.best_estimator_ is not None

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/neighbors/nca\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14092.py
cat coverage.cover
git checkout df7dd8391148a873d157328a4f0328528a0c4ed9
git apply /root/pre_state.patch
