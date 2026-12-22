#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f8b108d0c6f2f82b2dc4e32a6793f9d9ac9cf2f4 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f8b108d0c6f2f82b2dc4e32a6793f9d9ac9cf2f4
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/decomposition/kernel_pca.py b/sklearn/decomposition/kernel_pca.py
--- a/sklearn/decomposition/kernel_pca.py
+++ b/sklearn/decomposition/kernel_pca.py
@@ -8,6 +8,7 @@
 from scipy.sparse.linalg import eigsh
 
 from ..utils import check_random_state
+from ..utils.extmath import svd_flip
 from ..utils.validation import check_is_fitted, check_array
 from ..exceptions import NotFittedError
 from ..base import BaseEstimator, TransformerMixin, _UnstableOn32BitMixin
@@ -210,6 +211,10 @@ def _fit_transform(self, K):
                                                 maxiter=self.max_iter,
                                                 v0=v0)
 
+        # flip eigenvectors' sign to enforce deterministic output
+        self.alphas_, _ = svd_flip(self.alphas_,
+                                   np.empty_like(self.alphas_).T)
+
         # sort eigenvectors in descending order
         indices = self.lambdas_.argsort()[::-1]
         self.lambdas_ = self.lambdas_[indices]

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13241.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13241.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13241.py
@@ -0,0 +1,19 @@
+import numpy as np
+
+from sklearn.decomposition import KernelPCA
+from sklearn.utils.testing import assert_array_almost_equal
+
+
+def test_kernel_pca_rbf_sign_consistency():
+    # Use enough samples so KernelPCA(auto) takes the ARPACK path
+    # (n_samples > 200 and n_components < 10).
+    rng = np.random.RandomState(0)
+    X = rng.random_sample((300, 20))
+
+    kpca = KernelPCA(n_components=7, kernel='rbf', copy_X=False, n_jobs=-1)
+
+    X_fit_transformed = kpca.fit_transform(X)
+    X_fit_transformed_2 = kpca.fit(X).transform(X)
+
+    # The embedding should be deterministic; the current bug can flip signs.
+    assert_array_almost_equal(X_fit_transformed, X_fit_transformed_2)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/decomposition/kernel_pca\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13241.py
cat coverage.cover
git checkout f8b108d0c6f2f82b2dc4e32a6793f9d9ac9cf2f4
git apply /root/pre_state.patch
