#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 06632c0d185128a53c57ccc73b25b6408e90bb89 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 06632c0d185128a53c57ccc73b25b6408e90bb89
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14983.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14983.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14983.py
@@ -0,0 +1,10 @@
+from sklearn.model_selection import RepeatedKFold, RepeatedStratifiedKFold
+
+
+def test_repeated_kfold_and_stratified_kfold_repr():
+    assert repr(RepeatedKFold()) == (
+        "RepeatedKFold(n_splits=5, n_repeats=10, random_state=None)"
+    )
+    assert repr(RepeatedStratifiedKFold()) == (
+        "RepeatedStratifiedKFold(n_splits=5, n_repeats=10, random_state=None)"
+    )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/model_selection/_split\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-14983.py
cat coverage.cover
git checkout 06632c0d185128a53c57ccc73b25b6408e90bb89
git apply /root/pre_state.patch
