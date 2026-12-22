#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 26f690961a52946dd2f53bf0fdd4264b2ae5be90 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 26f690961a52946dd2f53bf0fdd4264b2ae5be90
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/feature_selection/mutual_info_.py b/sklearn/feature_selection/mutual_info_.py
--- a/sklearn/feature_selection/mutual_info_.py
+++ b/sklearn/feature_selection/mutual_info_.py
@@ -10,7 +10,7 @@
 from ..preprocessing import scale
 from ..utils import check_random_state
 from ..utils.fixes import _astype_copy_false
-from ..utils.validation import check_X_y
+from ..utils.validation import check_array, check_X_y
 from ..utils.multiclass import check_classification_targets
 
 
@@ -247,14 +247,16 @@ def _estimate_mi(X, y, discrete_features='auto', discrete_target=False,
     X, y = check_X_y(X, y, accept_sparse='csc', y_numeric=not discrete_target)
     n_samples, n_features = X.shape
 
-    if discrete_features == 'auto':
-        discrete_features = issparse(X)
-
-    if isinstance(discrete_features, bool):
+    if isinstance(discrete_features, (str, bool)):
+        if isinstance(discrete_features, str):
+            if discrete_features == 'auto':
+                discrete_features = issparse(X)
+            else:
+                raise ValueError("Invalid string value for discrete_features.")
         discrete_mask = np.empty(n_features, dtype=bool)
         discrete_mask.fill(discrete_features)
     else:
-        discrete_features = np.asarray(discrete_features)
+        discrete_features = check_array(discrete_features, ensure_2d=False)
         if discrete_features.dtype != 'bool':
             discrete_mask = np.zeros(n_features, dtype=bool)
             discrete_mask[discrete_features] = True

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13497.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13497.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13497.py
@@ -0,0 +1,34 @@
+import warnings
+
+import numpy as np
+
+from sklearn.feature_selection.mutual_info_ import mutual_info_classif
+from sklearn.utils import check_random_state
+from sklearn.utils.testing import assert_array_equal, assert_equal
+
+
+def test_mutual_info_classif_discrete_features_array_no_warning():
+    # Reuse the mixed-data setup from the existing test, but pass
+    # discrete_features as a NumPy array to exercise the buggy
+    # `discrete_features == 'auto'` comparison path in _estimate_mi.
+    rng = check_random_state(0)
+    X = rng.rand(1000, 3)
+    X[:, 1] += X[:, 0]
+    y = ((0.5 * X[:, 0] + X[:, 2]) > 0.5).astype(int)
+    X[:, 2] = X[:, 2] > 0.5
+
+    # Baseline using the already-supported list form.
+    mi_list = mutual_info_classif(
+        X, y, discrete_features=[2], n_neighbors=3, random_state=0
+    )
+
+    # The ndarray form should behave the same way and should not emit the
+    # NumPy comparison warning triggered by `discrete_features == 'auto'`.
+    with warnings.catch_warnings(record=True) as w:
+        warnings.simplefilter("always")
+        mi_array = mutual_info_classif(
+            X, y, discrete_features=np.array([2]), n_neighbors=3, random_state=0
+        )
+
+    assert_equal(len(w), 0)
+    assert_array_equal(mi_array, mi_list)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/feature_selection/mutual_info_\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13497.py
cat coverage.cover
git checkout 26f690961a52946dd2f53bf0fdd4264b2ae5be90
git apply /root/pre_state.patch
