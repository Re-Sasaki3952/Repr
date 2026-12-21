#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f91de695585c1fbc7d4f49ee061f64fcb1c2c4d8 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f91de695585c1fbc7d4f49ee061f64fcb1c2c4d8
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/pycode.py b/sympy/printing/pycode.py
--- a/sympy/printing/pycode.py
+++ b/sympy/printing/pycode.py
@@ -608,6 +608,13 @@ def _print_MatrixBase(self, expr):
             func = self._module_format('numpy.array')
         return "%s(%s)" % (func, self._print(expr.tolist()))
 
+    def _print_Identity(self, expr):
+        shape = expr.shape
+        if all([dim.is_Integer for dim in shape]):
+            return "%s(%s)" % (self._module_format('numpy.eye'), self._print(expr.shape[0]))
+        else:
+            raise NotImplementedError("Symbolic matrix dimensions are not yet supported for identity matrices")
+
     def _print_BlockMatrix(self, expr):
         return '{0}({1})'.format(self._module_format('numpy.block'),
                                  self._print(expr.args[0].tolist()))

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-17022.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-17022.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-17022.py
@@ -0,0 +1,12 @@
+from sympy import Identity, Matrix, MatrixSymbol, symbols
+from sympy.utilities.lambdify import lambdify
+
+
+def test_lambdify_identity_matrix_expression():
+    n = symbols('n', integer=True)
+    A = MatrixSymbol('A', n, n)
+    a = Matrix([[1, 2], [3, 4]])
+
+    f = lambdify(A, A + Identity(n), modules='sympy')
+
+    assert f(a) == Matrix([[2, 2], [3, 5]])

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/pycode\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-17022.p
cat coverage.cover
git checkout f91de695585c1fbc7d4f49ee061f64fcb1c2c4d8
git apply /root/pre_state.patch
