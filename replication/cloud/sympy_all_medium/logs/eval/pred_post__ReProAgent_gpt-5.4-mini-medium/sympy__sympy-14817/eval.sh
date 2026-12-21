#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 0dbdc0ea83d339936da175f8c3a97d0d6bafb9f8 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 0dbdc0ea83d339936da175f8c3a97d0d6bafb9f8
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/pretty/pretty.py b/sympy/printing/pretty/pretty.py
--- a/sympy/printing/pretty/pretty.py
+++ b/sympy/printing/pretty/pretty.py
@@ -825,7 +825,8 @@ def _print_MatAdd(self, expr):
             if s is None:
                 s = pform     # First element
             else:
-                if S(item.args[0]).is_negative:
+                coeff = item.as_coeff_mmul()[0]
+                if _coeff_isneg(S(coeff)):
                     s = prettyForm(*stringPict.next(s, ' '))
                     pform = self._print(item)
                 else:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-14817.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-14817.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-14817.py
@@ -0,0 +1,10 @@
+from sympy import symbols
+from sympy.matrices import MatrixSymbol
+from sympy.printing.pretty.pretty import pretty
+
+
+def test_pretty_MatAdd_with_non_identifier_MatrixSymbol_name():
+    n = symbols('n')
+    expr = MatrixSymbol('x', n, n) + MatrixSymbol('y*', n, n)
+
+    assert pretty(expr) == 'x + y*'

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/pretty/pretty\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-14817.p
cat coverage.cover
git checkout 0dbdc0ea83d339936da175f8c3a97d0d6bafb9f8
git apply /root/pre_state.patch
