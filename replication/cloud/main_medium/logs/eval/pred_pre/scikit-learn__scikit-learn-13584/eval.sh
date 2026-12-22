#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 0e3c1879b06d839171b7d0a607d71bbb19a966a9 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 0e3c1879b06d839171b7d0a607d71bbb19a966a9
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -v --no-use-pep517 --no-build-isolation -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13584.py b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13584.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13584.py
@@ -0,0 +1,15 @@
+import numpy as np
+
+from sklearn import set_config
+from sklearn.linear_model import LogisticRegressionCV
+
+
+def test_print_changed_only_with_vector_parameter_repr():
+    try:
+        set_config(print_changed_only=True)
+
+        clf = LogisticRegressionCV(Cs=np.array([0.1, 1]))
+
+        assert repr(clf) == "LogisticRegressionCV(Cs=array([0.1, 1. ]))"
+    finally:
+        set_config(print_changed_only=False)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sklearn/utils/_pprint\.py)' -m pytest --no-header -rA  -p no:cacheprovider sklearn/tests/test_repro_agent_scikit-learn__scikit-learn-13584.py
cat coverage.cover
git checkout 0e3c1879b06d839171b7d0a607d71bbb19a966a9
git apply /root/pre_state.patch
