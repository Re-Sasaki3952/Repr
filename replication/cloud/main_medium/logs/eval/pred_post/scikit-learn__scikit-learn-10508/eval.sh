#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD c753b77ac49e72ebc0fe5e3c2369fe628f975017 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff c753b77ac49e72ebc0fe5e3c2369fe628f975017
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/preprocessing/label.py b/sklearn/preprocessing/label.py
--- a/sklearn/preprocessing/label.py
+++ b/sklearn/preprocessing/label.py
@@ -126,6 +126,9 @@ def transform(self, y):
         """
         check_is_fitted(self, 'classes_')
         y = column_or_1d(y, warn=True)
+        # transform of empty array is empty array
+        if _num_samples(y) == 0:
+            return np.array([])
 
         classes = np.unique(y)
         if len(np.intersect1d(classes, self.classes_)) < len(classes):
@@ -147,6 +150,10 @@ def inverse_transform(self, y):
         y : numpy array of shape [n_samples]
         """
         check_is_fitted(self, 'classes_')
+        y = column_or_1d(y, warn=True)
+        # inverse transform of empty array is empty array
+        if _num_samples(y) == 0:
+            return np.array([])
 
         diff = np.setdiff1d(y, np.arange(len(self.classes_)))
         if len(diff):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10508.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10508.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10508.py
@@ -0,0 +1,15 @@
+import numpy as np
+
+from sklearn.preprocessing.label import LabelEncoder
+from sklearn.utils.testing import assert_array_equal
+from sklearn.utils.testing import assert_equal
+
+
+def test_label_encoder_transform_empty_list_string_labels():
+    le = LabelEncoder()
+    le.fit(["a", "b"])
+
+    result = le.transform([])
+
+    assert_array_equal(result, np.array([], dtype=np.intp))
+    assert_equal(result.dtype.kind, "i")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/preprocessing/label\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-10508.py
cat coverage.cover
git checkout c753b77ac49e72ebc0fe5e3c2369fe628f975017
git apply /root/pre_state.patch
