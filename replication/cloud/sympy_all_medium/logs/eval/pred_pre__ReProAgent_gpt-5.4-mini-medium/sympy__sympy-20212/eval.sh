#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a106f4782a9dbe7f8fd16030f15401d977e03ae9 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a106f4782a9dbe7f8fd16030f15401d977e03ae9
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-20212.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-20212.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-20212.py
@@ -0,0 +1,5 @@
+from sympy import oo, zoo
+
+
+def test_0_pow_negative_infinity_returns_zoo():
+    assert 0**(-oo) is zoo

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/core/power\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-20212.p
cat coverage.cover
git checkout a106f4782a9dbe7f8fd16030f15401d977e03ae9
git apply /root/pre_state.patch
