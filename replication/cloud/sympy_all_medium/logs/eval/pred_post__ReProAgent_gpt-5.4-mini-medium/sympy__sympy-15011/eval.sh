#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b7c5ba2bf3ffd5cf453b25af7c8ddd9a639800cb >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b7c5ba2bf3ffd5cf453b25af7c8ddd9a639800cb
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/utilities/lambdify.py b/sympy/utilities/lambdify.py
--- a/sympy/utilities/lambdify.py
+++ b/sympy/utilities/lambdify.py
@@ -700,14 +700,13 @@ def _is_safe_ident(cls, ident):
             return isinstance(ident, str) and cls._safe_ident_re.match(ident) \
                 and not (keyword.iskeyword(ident) or ident == 'None')
 
-
     def _preprocess(self, args, expr):
         """Preprocess args, expr to replace arguments that do not map
         to valid Python identifiers.
 
         Returns string form of args, and updated expr.
         """
-        from sympy import Dummy, Symbol, Function, flatten
+        from sympy import Dummy, Symbol, MatrixSymbol, Function, flatten
         from sympy.matrices import DeferredVector
 
         dummify = self._dummify
@@ -725,7 +724,7 @@ def _preprocess(self, args, expr):
                 argstrs.append(nested_argstrs)
             elif isinstance(arg, DeferredVector):
                 argstrs.append(str(arg))
-            elif isinstance(arg, Symbol):
+            elif isinstance(arg, Symbol) or isinstance(arg, MatrixSymbol):
                 argrep = self._argrepr(arg)
 
                 if dummify or not self._is_safe_ident(argrep):
@@ -739,7 +738,14 @@ def _preprocess(self, args, expr):
                 argstrs.append(self._argrepr(dummy))
                 expr = self._subexpr(expr, {arg: dummy})
             else:
-                argstrs.append(str(arg))
+                argrep = self._argrepr(arg)
+
+                if dummify:
+                    dummy = Dummy()
+                    argstrs.append(self._argrepr(dummy))
+                    expr = self._subexpr(expr, {arg: dummy})
+                else:
+                    argstrs.append(str(arg))
 
         return argstrs, expr
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-15011.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-15011.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-15011.py
@@ -0,0 +1,9 @@
+import sympy as sy
+
+
+def test_lambdify_matrixsymbol_dummify_invalid_name():
+    curlyv = sy.MatrixSymbol("{v}", 2, 1)
+
+    f = sy.lambdify(curlyv, curlyv, modules="sympy", dummify=True)
+
+    assert f(sy.Matrix([[1], [2]])) == sy.Matrix([[1], [2]])

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/utilities/lambdify\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-15011.p
cat coverage.cover
git checkout b7c5ba2bf3ffd5cf453b25af7c8ddd9a639800cb
git apply /root/pre_state.patch
