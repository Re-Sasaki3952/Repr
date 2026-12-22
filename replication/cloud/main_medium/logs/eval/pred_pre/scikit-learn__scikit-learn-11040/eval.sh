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
