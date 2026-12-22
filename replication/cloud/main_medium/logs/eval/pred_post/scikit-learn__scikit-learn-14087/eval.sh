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
diff --git a/sklearn/linear_model/logistic.py b/sklearn/linear_model/logistic.py
--- a/sklearn/linear_model/logistic.py
+++ b/sklearn/linear_model/logistic.py
@@ -2170,7 +2170,7 @@ def fit(self, X, y, sample_weight=None):
                 # Take the best scores across every fold and the average of
                 # all coefficients corresponding to the best scores.
                 best_indices = np.argmax(scores, axis=1)
-                if self.multi_class == 'ovr':
+                if multi_class == 'ovr':
                     w = np.mean([coefs_paths[i, best_indices[i], :]
                                  for i in range(len(folds))], axis=0)
                 else:
@@ -2180,8 +2180,11 @@ def fit(self, X, y, sample_weight=None):
                 best_indices_C = best_indices % len(self.Cs_)
                 self.C_.append(np.mean(self.Cs_[best_indices_C]))
 
-                best_indices_l1 = best_indices // len(self.Cs_)
-                self.l1_ratio_.append(np.mean(l1_ratios_[best_indices_l1]))
+                if self.penalty == 'elasticnet':
+                    best_indices_l1 = best_indices // len(self.Cs_)
+                    self.l1_ratio_.append(np.mean(l1_ratios_[best_indices_l1]))
+                else:
+                    self.l1_ratio_.append(None)
 
             if multi_class == 'multinomial':
                 self.C_ = np.tile(self.C_, n_classes)

EOF_114329324912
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
