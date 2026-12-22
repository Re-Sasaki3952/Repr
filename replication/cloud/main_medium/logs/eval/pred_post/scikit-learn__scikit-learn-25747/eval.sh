#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 2c867b8f822eb7a684f0d5c4359e4426e1c9cfe0 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 2c867b8f822eb7a684f0d5c4359e4426e1c9cfe0
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/utils/_set_output.py b/sklearn/utils/_set_output.py
--- a/sklearn/utils/_set_output.py
+++ b/sklearn/utils/_set_output.py
@@ -34,7 +34,7 @@ def _wrap_in_pandas_container(
         `range(n_features)`.
 
     index : array-like, default=None
-        Index for data.
+        Index for data. `index` is ignored if `data_to_wrap` is already a DataFrame.
 
     Returns
     -------
@@ -55,8 +55,6 @@ def _wrap_in_pandas_container(
     if isinstance(data_to_wrap, pd.DataFrame):
         if columns is not None:
             data_to_wrap.columns = columns
-        if index is not None:
-            data_to_wrap.index = index
         return data_to_wrap
 
     return pd.DataFrame(data_to_wrap, index=index, columns=columns)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25747.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25747.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25747.py
@@ -0,0 +1,33 @@
+import pytest
+
+from sklearn import config_context
+from sklearn.base import BaseEstimator, TransformerMixin
+from sklearn.pipeline import make_union
+
+
+def test_make_union_with_aggregating_transformer_and_pandas_output():
+    pd = pytest.importorskip("pandas")
+
+    index = pd.date_range(
+        start="2020-01-01", end="2020-01-05", inclusive="left", freq="H"
+    )
+    data = pd.DataFrame(index=index, data={"value": [10] * len(index)})
+    data["date"] = index.date
+
+    class MyTransformer(BaseEstimator, TransformerMixin):
+        def fit(self, X, y=None, **kwargs):
+            return self
+
+        def transform(self, X, y=None):
+            return X["value"].groupby(X["date"]).sum()
+
+        def get_feature_names_out(self, input_features=None):
+            return ["value"]
+
+    with config_context(transform_output="pandas"):
+        X_trans = make_union(MyTransformer()).fit_transform(data)
+
+    assert isinstance(X_trans, pd.DataFrame)
+    assert X_trans.shape == (4, 1)
+    assert X_trans.index.equals(pd.Index(pd.unique(data["date"])))
+    assert X_trans.iloc[:, 0].tolist() == [240] * 4

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/utils/_set_output\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-25747.py
cat coverage.cover
git checkout 2c867b8f822eb7a684f0d5c4359e4426e1c9cfe0
git apply /root/pre_state.patch
