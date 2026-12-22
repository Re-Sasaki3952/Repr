#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4143356c3c51831300789e4fdf795d83716dbab6 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4143356c3c51831300789e4fdf795d83716dbab6
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-11281.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-11281.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-11281.py
@@ -0,0 +1,22 @@
+import numpy as np
+import pytest
+
+from sklearn.mixture import BayesianGaussianMixture, GaussianMixture
+
+
+@pytest.mark.parametrize("Estimator", [GaussianMixture, BayesianGaussianMixture])
+def test_mixture_fit_predict_and_labels_(Estimator):
+    X = np.random.RandomState(0).rand(10, 2)
+
+    estimator = Estimator(n_components=2, random_state=0)
+
+    labels_fit_predict = estimator.fit_predict(X)
+
+    assert labels_fit_predict.ndim == 1
+    assert labels_fit_predict.shape == (X.shape[0],)
+
+    labels_predict = Estimator(n_components=2, random_state=0).fit(X).predict(X)
+    np.testing.assert_array_equal(labels_fit_predict, labels_predict)
+
+    assert hasattr(estimator, "labels_")
+    np.testing.assert_array_equal(estimator.labels_, labels_fit_predict)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/mixture/base\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-11281.py
cat coverage.cover
git checkout 4143356c3c51831300789e4fdf795d83716dbab6
git apply /root/pre_state.patch
