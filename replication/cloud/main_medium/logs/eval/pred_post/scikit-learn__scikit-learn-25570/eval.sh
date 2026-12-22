#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD cd25abee0ad0ac95225d4a9be8948eff69f49690 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff cd25abee0ad0ac95225d4a9be8948eff69f49690
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/compose/_column_transformer.py b/sklearn/compose/_column_transformer.py
--- a/sklearn/compose/_column_transformer.py
+++ b/sklearn/compose/_column_transformer.py
@@ -865,7 +865,9 @@ def _hstack(self, Xs):
                 transformer_names = [
                     t[0] for t in self._iter(fitted=True, replace_strings=True)
                 ]
-                feature_names_outs = [X.columns for X in Xs]
+                # Selection of columns might be empty.
+                # Hence feature names are filtered for non-emptiness.
+                feature_names_outs = [X.columns for X in Xs if X.shape[1] != 0]
                 names_out = self._add_prefix_for_feature_names_out(
                     list(zip(transformer_names, feature_names_outs))
                 )

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25570.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25570.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25570.py
@@ -0,0 +1,31 @@
+"""Regression test for ColumnTransformer pandas output with empty feature selection."""
+
+import pytest
+
+from sklearn.compose import ColumnTransformer
+from sklearn.preprocessing import StandardScaler
+from sklearn.utils._testing import assert_array_equal
+
+
+def test_column_transformer_pandas_output_ignores_empty_transformer():
+    pd = pytest.importorskip("pandas")
+
+    X = pd.DataFrame(
+        data=[[1.0, 2.0, 3.0, 4.0], [4.0, 2.0, 2.0, 5.0]],
+        columns=["a", "b", "c", "d"],
+        index=[10, 20],
+    )
+
+    ct = ColumnTransformer(
+        [
+            ("empty", "passthrough", []),
+            ("numerical", StandardScaler(), ["a", "b", "c"]),
+        ]
+    ).set_output(transform="pandas")
+
+    X_trans = ct.fit_transform(X)
+
+    assert isinstance(X_trans, pd.DataFrame)
+    assert X_trans.shape == (2, 3)
+    assert_array_equal(X_trans.columns, ct.get_feature_names_out())
+    assert_array_equal(X_trans.index, X.index)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/compose/_column_transformer\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25570.py
cat coverage.cover
git checkout cd25abee0ad0ac95225d4a9be8948eff69f49690
git apply /root/pre_state.patch
