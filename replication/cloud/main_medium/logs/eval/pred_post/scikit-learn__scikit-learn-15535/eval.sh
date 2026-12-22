#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 70b0ddea992c01df1a41588fa9e2d130fb6b13f8 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 70b0ddea992c01df1a41588fa9e2d130fb6b13f8
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/metrics/cluster/_supervised.py b/sklearn/metrics/cluster/_supervised.py
--- a/sklearn/metrics/cluster/_supervised.py
+++ b/sklearn/metrics/cluster/_supervised.py
@@ -43,10 +43,10 @@ def check_clusterings(labels_true, labels_pred):
         The predicted labels.
     """
     labels_true = check_array(
-        labels_true, ensure_2d=False, ensure_min_samples=0
+        labels_true, ensure_2d=False, ensure_min_samples=0, dtype=None,
     )
     labels_pred = check_array(
-        labels_pred, ensure_2d=False, ensure_min_samples=0
+        labels_pred, ensure_2d=False, ensure_min_samples=0, dtype=None,
     )
 
     # input checks

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-15535.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-15535.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-15535.py
@@ -0,0 +1,14 @@
+import numpy as np
+
+from sklearn.metrics.cluster import mutual_info_score
+from sklearn.utils._testing import assert_almost_equal
+from sklearn.utils._testing import ignore_warnings
+
+
+@ignore_warnings(category=FutureWarning)
+def test_mutual_info_score_with_object_string_labels():
+    labels = np.array(["a", "b", "a", "b"], dtype=object)
+
+    score = mutual_info_score(labels, labels)
+
+    assert_almost_equal(score, np.log(2.0))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/metrics/cluster/_supervised\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-15535.py
cat coverage.cover
git checkout 70b0ddea992c01df1a41588fa9e2d130fb6b13f8
git apply /root/pre_state.patch
