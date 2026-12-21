#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 84c125972ad535b2dfb245f8d311d347b45e5b8a >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 84c125972ad535b2dfb245f8d311d347b45e5b8a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/latex.py b/sympy/printing/latex.py
--- a/sympy/printing/latex.py
+++ b/sympy/printing/latex.py
@@ -1657,9 +1657,9 @@ def _print_SeqFormula(self, s):
         else:
             printset = tuple(s)
 
-        return (r"\left\["
+        return (r"\left["
               + r", ".join(self._print(el) for el in printset)
-              + r"\right\]")
+              + r"\right]")
 
     _print_SeqPer = _print_SeqFormula
     _print_SeqAdd = _print_SeqFormula

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-13971.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-13971.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-13971.py
@@ -0,0 +1,10 @@
+from sympy import SeqFormula, oo, symbols
+from sympy.printing.latex import latex
+
+
+def test_seqformula_latex_uses_unescaped_square_brackets():
+    n = symbols('n', integer=True)
+
+    expr = SeqFormula(n**2, (n, 0, oo))
+
+    assert latex(expr) == r'\left[0, 1, 4, 9, \ldots\right]'

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/latex\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-13971.p
cat coverage.cover
git checkout 84c125972ad535b2dfb245f8d311d347b45e5b8a
git apply /root/pre_state.patch
