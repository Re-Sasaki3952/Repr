#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 15f56f3b0006d2ed2c29bde3c43e91618012c849 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 15f56f3b0006d2ed2c29bde3c43e91618012c849
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/latex.py b/sympy/printing/latex.py
--- a/sympy/printing/latex.py
+++ b/sympy/printing/latex.py
@@ -1438,7 +1438,10 @@ def _print_MatrixBase(self, expr):
 
     def _print_MatrixElement(self, expr):
         return self.parenthesize(expr.parent, PRECEDENCE["Atom"], strict=True) \
-            + '_{%s, %s}' % (expr.i, expr.j)
+            + '_{%s, %s}' % (
+            self._print(expr.i),
+            self._print(expr.j)
+        )
 
     def _print_MatrixSlice(self, expr):
         def latexslice(x):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-15609.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-15609.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-15609.py
@@ -0,0 +1,9 @@
+from sympy import MatrixSymbol, latex, symbols
+
+
+def test_latex_matrixmul_indexed_expression_compilable():
+    i, j, k = symbols("i j k")
+    M = MatrixSymbol("M", k, k)
+    N = MatrixSymbol("N", k, k)
+
+    assert latex((M*N)[i, j]) == r"\sum_{i_{1}=0}^{k - 1} M_{i, i_{1}} N_{i_{1}, j}"

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/latex\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-15609.p
cat coverage.cover
git checkout 15f56f3b0006d2ed2c29bde3c43e91618012c849
git apply /root/pre_state.patch
