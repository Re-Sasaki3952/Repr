#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b8a4da8baa1137f173e7035f104067c7d2ffde22 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b8a4da8baa1137f173e7035f104067c7d2ffde22
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/cluster/_affinity_propagation.py b/sklearn/cluster/_affinity_propagation.py
--- a/sklearn/cluster/_affinity_propagation.py
+++ b/sklearn/cluster/_affinity_propagation.py
@@ -194,17 +194,19 @@ def affinity_propagation(S, preference=None, convergence_iter=15, max_iter=200,
             unconverged = (np.sum((se == convergence_iter) + (se == 0))
                            != n_samples)
             if (not unconverged and (K > 0)) or (it == max_iter):
+                never_converged = False
                 if verbose:
                     print("Converged after %d iterations." % it)
                 break
     else:
+        never_converged = True
         if verbose:
             print("Did not converge")
 
     I = np.flatnonzero(E)
     K = I.size  # Identify exemplars
 
-    if K > 0:
+    if K > 0 and not never_converged:
         c = np.argmax(S[:, I], axis=1)
         c[I] = np.arange(K)  # Identify clusters
         # Refine the final set of exemplars and clusters and return results
@@ -408,6 +410,7 @@ def predict(self, X):
             Cluster labels.
         """
         check_is_fitted(self)
+        X = check_array(X)
         if not hasattr(self, "cluster_centers_"):
             raise ValueError("Predict method is not supported when "
                              "affinity='precomputed'.")

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-15512.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-15512.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-15512.py
@@ -0,0 +1,28 @@
+import numpy as np
+
+from sklearn.cluster import AffinityPropagation
+from sklearn.exceptions import ConvergenceWarning
+from sklearn.utils._testing import assert_array_equal, assert_warns
+
+
+def test_affinity_propagation_non_convergence_returns_noise_labels():
+    # Regression test for non-converged affinity propagation.
+    # The documented behavior is to return no cluster centers and -1 labels
+    # when max_iter is reached before convergence.
+    X = np.array([
+        [1, 0, 0, 0, 0, 0],
+        [0, 1, 1, 1, 0, 0],
+        [0, 0, 1, 0, 0, 1],
+    ])
+
+    af = AffinityPropagation(
+        affinity="euclidean",
+        copy=False,
+        max_iter=2,
+    )
+
+    assert_warns(ConvergenceWarning, af.fit, X)
+
+    assert_array_equal(np.empty((0, X.shape[1])), af.cluster_centers_)
+    assert_array_equal(np.array([]), af.cluster_centers_indices_)
+    assert_array_equal(np.array([-1, -1, -1]), af.labels_)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/cluster/_affinity_propagation\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-15512.py
cat coverage.cover
git checkout b8a4da8baa1137f173e7035f104067c7d2ffde22
git apply /root/pre_state.patch
