#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 96a02f3934952d486589dddd3f00b40d5a5ab5f2 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 96a02f3934952d486589dddd3f00b40d5a5ab5f2
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/neighbors/base.py b/sklearn/neighbors/base.py
--- a/sklearn/neighbors/base.py
+++ b/sklearn/neighbors/base.py
@@ -258,6 +258,12 @@ def _fit(self, X):
                     "Expected n_neighbors > 0. Got %d" %
                     self.n_neighbors
                 )
+            else:
+                if not np.issubdtype(type(self.n_neighbors), np.integer):
+                    raise TypeError(
+                        "n_neighbors does not take %s value, "
+                        "enter integer value" %
+                        type(self.n_neighbors))
 
         return self
 
@@ -327,6 +333,17 @@ class from an array representing our data set and ask who's
 
         if n_neighbors is None:
             n_neighbors = self.n_neighbors
+        elif n_neighbors <= 0:
+            raise ValueError(
+                "Expected n_neighbors > 0. Got %d" %
+                n_neighbors
+            )
+        else:
+            if not np.issubdtype(type(n_neighbors), np.integer):
+                raise TypeError(
+                    "n_neighbors does not take %s value, "
+                    "enter integer value" %
+                    type(n_neighbors))
 
         if X is not None:
             query_is_train = False

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-11040.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-11040.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-11040.py
@@ -0,0 +1,21 @@
+import pytest
+from numpy.testing import assert_array_equal
+
+from sklearn.datasets import make_blobs
+from sklearn.neighbors import NearestNeighbors
+
+
+def test_float_n_neighbors_validation_and_kneighbors_accepts_float():
+    X, _ = make_blobs(n_samples=20, n_features=2, random_state=0)
+
+    msg = r"n_neighbors.*(integer|int)"
+
+    with pytest.raises((TypeError, ValueError), match=msg):
+        NearestNeighbors(n_neighbors=3.0).fit(X)
+
+    neighbors = NearestNeighbors(n_neighbors=3).fit(X)
+
+    ind_float = neighbors.kneighbors(X, n_neighbors=3.0, return_distance=False)
+    ind_int = neighbors.kneighbors(X, n_neighbors=3, return_distance=False)
+
+    assert_array_equal(ind_float, ind_int)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/neighbors/base\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-11040.py
cat coverage.cover
git checkout 96a02f3934952d486589dddd3f00b40d5a5ab5f2
git apply /root/pre_state.patch
