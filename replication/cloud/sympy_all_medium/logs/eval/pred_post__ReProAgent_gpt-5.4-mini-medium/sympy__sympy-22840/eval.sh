#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d822fcba181155b85ff2b29fe525adbafb22b448 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d822fcba181155b85ff2b29fe525adbafb22b448
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/simplify/cse_main.py b/sympy/simplify/cse_main.py
--- a/sympy/simplify/cse_main.py
+++ b/sympy/simplify/cse_main.py
@@ -567,6 +567,7 @@ def tree_cse(exprs, symbols, opt_subs=None, order='canonical', ignore=()):
         Substitutions containing any Symbol from ``ignore`` will be ignored.
     """
     from sympy.matrices.expressions import MatrixExpr, MatrixSymbol, MatMul, MatAdd
+    from sympy.matrices.expressions.matexpr import MatrixElement
     from sympy.polys.rootoftools import RootOf
 
     if opt_subs is None:
@@ -586,7 +587,10 @@ def _find_repeated(expr):
         if isinstance(expr, RootOf):
             return
 
-        if isinstance(expr, Basic) and (expr.is_Atom or expr.is_Order):
+        if isinstance(expr, Basic) and (
+                expr.is_Atom or
+                expr.is_Order or
+                isinstance(expr, (MatrixSymbol, MatrixElement))):
             if expr.is_Symbol:
                 excluded_symbols.add(expr)
             return

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-22840.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-22840.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-22840.py
@@ -0,0 +1,16 @@
+import sympy as sp
+
+
+def test_cse_does_not_extract_matrixsymbol_parents_from_indexed_scalars():
+    # Regression test for cse() incorrectly treating MatrixSymbol parents
+    # as common subexpressions when the actual expressions are scalar
+    # MatrixElement accesses.
+    A = sp.MatrixSymbol("A", 2, 2)
+    B = sp.MatrixSymbol("B", 2, 2)
+
+    exprs = [A[0, 0] + B[0, 0], A[1, 1] + B[1, 1]]
+
+    replacements, reduced = sp.cse(exprs)
+
+    assert replacements == []
+    assert reduced == exprs

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/simplify/cse_main\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-22840.p
cat coverage.cover
git checkout d822fcba181155b85ff2b29fe525adbafb22b448
git apply /root/pre_state.patch
