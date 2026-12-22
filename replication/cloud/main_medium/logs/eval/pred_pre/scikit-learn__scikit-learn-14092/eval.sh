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
