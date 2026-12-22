#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 02dc9ed680e7f53f1b0d410dcdd37341c7958eb1 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 02dc9ed680e7f53f1b0d410dcdd37341c7958eb1
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/preprocessing/_encoders.py b/sklearn/preprocessing/_encoders.py
--- a/sklearn/preprocessing/_encoders.py
+++ b/sklearn/preprocessing/_encoders.py
@@ -110,7 +110,14 @@ def _transform(self, X, handle_unknown='error'):
                     # continue `The rows are marked `X_mask` and will be
                     # removed later.
                     X_mask[:, i] = valid_mask
-                    Xi = Xi.copy()
+                    # cast Xi into the largest string type necessary
+                    # to handle different lengths of numpy strings
+                    if (self.categories_[i].dtype.kind in ('U', 'S')
+                            and self.categories_[i].itemsize > Xi.itemsize):
+                        Xi = Xi.astype(self.categories_[i].dtype)
+                    else:
+                        Xi = Xi.copy()
+
                     Xi[~valid_mask] = self.categories_[i][0]
             _, encoded = _encode(Xi, self.categories_[i], encode=True)
             X_int[:, i] = encoded

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-12471.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-12471.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-12471.py
@@ -0,0 +1,25 @@
+# -*- coding: utf-8 -*-
+
+import numpy as np
+
+from sklearn.preprocessing import OneHotEncoder
+from sklearn.utils.testing import assert_array_equal
+
+
+def test_one_hot_encoder_handle_unknown_string_categories():
+    # Fixed-width NumPy string arrays are important here: the buggy code path
+    # mutates unknown entries in-place and can truncate the replacement string.
+    train = np.array(['22', '333', '4444', '11111111']).reshape((-1, 1))
+    test = np.array(['55555', '22']).reshape((-1, 1))
+
+    ohe = OneHotEncoder(dtype=bool, handle_unknown='ignore')
+    ohe.fit(train)
+    transformed = ohe.transform(test).toarray()
+
+    expected = np.array(
+        [[False, False, False, False],
+         [False, True,  False, False]],
+        dtype=bool,
+    )
+
+    assert_array_equal(transformed, expected)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/preprocessing/_encoders\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-12471.py
cat coverage.cover
git checkout 02dc9ed680e7f53f1b0d410dcdd37341c7958eb1
git apply /root/pre_state.patch
