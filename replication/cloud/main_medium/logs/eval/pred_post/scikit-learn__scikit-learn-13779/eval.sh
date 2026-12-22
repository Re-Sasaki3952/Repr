#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b34751b7ed02b2cfcc36037fb729d4360480a299 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b34751b7ed02b2cfcc36037fb729d4360480a299
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/ensemble/voting.py b/sklearn/ensemble/voting.py
--- a/sklearn/ensemble/voting.py
+++ b/sklearn/ensemble/voting.py
@@ -78,6 +78,8 @@ def fit(self, X, y, sample_weight=None):
 
         if sample_weight is not None:
             for name, step in self.estimators:
+                if step is None:
+                    continue
                 if not has_fit_parameter(step, 'sample_weight'):
                     raise ValueError('Underlying estimator \'%s\' does not'
                                      ' support sample weights.' % name)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13779.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13779.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13779.py
@@ -0,0 +1,35 @@
+"""Regression test for VotingClassifier sample_weight + None estimator."""
+
+import numpy as np
+import pytest
+from sklearn.datasets import load_iris
+from sklearn.ensemble import RandomForestClassifier, VotingClassifier
+from sklearn.linear_model import LogisticRegression
+
+
+@pytest.mark.filterwarnings("ignore: Default solver will be changed")  # 0.22
+@pytest.mark.filterwarnings("ignore: Default multi_class will")  # 0.22
+@pytest.mark.filterwarnings("ignore:The default value of n_estimators")
+def test_voting_classifier_sample_weight_with_none_estimator():
+    X, y = load_iris(return_X_y=True)
+    sample_weight = np.ones(y.shape)
+
+    voter = VotingClassifier(
+        estimators=[
+            ("lr", LogisticRegression(max_iter=1000, random_state=0)),
+            ("rf", RandomForestClassifier(random_state=0)),
+        ],
+        voting="hard",
+    )
+
+    # Baseline fit should work with sample_weight.
+    voter.fit(X, y, sample_weight=sample_weight)
+    assert voter.predict(X).shape == y.shape
+
+    # Removing one estimator should not break fitting with sample_weight.
+    voter.set_params(lr=None)
+    voter.fit(X, y, sample_weight=sample_weight)
+
+    assert dict(voter.estimators)["lr"] is None
+    assert len(voter.estimators_) == 1
+    assert voter.predict(X).shape == y.shape

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/ensemble/voting\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13779.py
cat coverage.cover
git checkout b34751b7ed02b2cfcc36037fb729d4360480a299
git apply /root/pre_state.patch
