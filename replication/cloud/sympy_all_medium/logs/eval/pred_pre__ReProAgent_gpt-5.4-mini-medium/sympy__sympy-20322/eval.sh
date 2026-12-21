#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD ab864967e71c950a15771bb6c3723636026ba876 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff ab864967e71c950a15771bb6c3723636026ba876
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-20322.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-20322.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-20322.py
@@ -0,0 +1,9 @@
+from sympy import Rational, Symbol, ceiling, sympify
+
+
+def test_sympify_simplify_ceiling_consistent_evaluate_flag():
+    x = Symbol('x')
+    expected = 4*ceiling(x/4 - Rational(3, 4))
+
+    assert sympify('4*ceiling(x/4 - 3/4)', evaluate=False).simplify() == expected
+    assert sympify('4*ceiling(x/4 - 3/4)', evaluate=True).simplify() == expected

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/core/mul\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-20322.p
cat coverage.cover
git checkout ab864967e71c950a15771bb6c3723636026ba876
git apply /root/pre_state.patch
