#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 62000f37b8821573ba00280524ffb4ac4a380875 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 62000f37b8821573ba00280524ffb4ac4a380875
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/core/expr.py b/sympy/core/expr.py
--- a/sympy/core/expr.py
+++ b/sympy/core/expr.py
@@ -121,7 +121,7 @@ def _hashable_content(self):
 
     def __eq__(self, other):
         try:
-            other = sympify(other)
+            other = _sympify(other)
             if not isinstance(other, Expr):
                 return False
         except (SympifyError, SyntaxError):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-18057.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-18057.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-18057.py
@@ -0,0 +1,18 @@
+"""Regression test for SymPy equality against arbitrary objects.
+
+This reproduces an issue where Expr.__eq__ calls sympify(other), which
+incorrectly interprets an unknown object's __repr__ as SymPy code.
+"""
+
+
+from sympy import Symbol
+
+
+def test_symbol_equality_does_not_eval_unknown_object_repr():
+    class C:
+        def __repr__(self):
+            return "x.y"
+
+    obj = C()
+
+    assert Symbol("x") != obj

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/core/expr\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-18057.p
cat coverage.cover
git checkout 62000f37b8821573ba00280524ffb4ac4a380875
git apply /root/pre_state.patch
