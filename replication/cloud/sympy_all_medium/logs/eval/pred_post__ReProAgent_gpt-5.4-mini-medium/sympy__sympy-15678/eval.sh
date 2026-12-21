#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 31c68eef3ffef39e2e792b0ec92cd92b7010eb2a >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 31c68eef3ffef39e2e792b0ec92cd92b7010eb2a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/geometry/util.py b/sympy/geometry/util.py
--- a/sympy/geometry/util.py
+++ b/sympy/geometry/util.py
@@ -570,12 +570,19 @@ def idiff(eq, y, x, n=1):
         y = y[0]
     elif isinstance(y, Symbol):
         dep = {y}
+    elif isinstance(y, Function):
+        pass
     else:
-        raise ValueError("expecting x-dependent symbol(s) but got: %s" % y)
+        raise ValueError("expecting x-dependent symbol(s) or function(s) but got: %s" % y)
 
     f = dict([(s, Function(
         s.name)(x)) for s in eq.free_symbols if s != x and s in dep])
-    dydx = Function(y.name)(x).diff(x)
+
+    if isinstance(y, Symbol):
+        dydx = Function(y.name)(x).diff(x)
+    else:
+        dydx = y.diff(x)
+
     eq = eq.subs(f)
     derivs = {}
     for i in range(n):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-15678.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-15678.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-15678.py
@@ -0,0 +1,13 @@
+from sympy import Eq, Function, exp, symbols
+from sympy.geometry.util import idiff
+
+
+def test_idiff_supports_Eq_and_applied_function():
+    x, y = symbols('x y')
+    f = Function('f')
+
+    expected_y = (x + 1)*exp(x - y)/(y + 1)
+    expected_f = expected_y.subs(y, f(x))
+
+    assert idiff(Eq(y*exp(y), x*exp(x)), y, x) == expected_y
+    assert idiff(Eq(f(x)*exp(f(x)), x*exp(x)), f(x), x) == expected_f

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/geometry/util\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-15678.p
cat coverage.cover
git checkout 31c68eef3ffef39e2e792b0ec92cd92b7010eb2a
git apply /root/pre_state.patch
