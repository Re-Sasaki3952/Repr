#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 126f80578140e752ad5135aac77b8ff887eede3e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 126f80578140e752ad5135aac77b8ff887eede3e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/functions/elementary/complexes.py b/sympy/functions/elementary/complexes.py
--- a/sympy/functions/elementary/complexes.py
+++ b/sympy/functions/elementary/complexes.py
@@ -607,6 +607,8 @@ def eval(cls, arg):
             arg2 = -S.ImaginaryUnit * arg
             if arg2.is_extended_nonnegative:
                 return arg2
+        if arg.is_extended_real:
+            return
         # reject result if all new conjugates are just wrappers around
         # an expression that was already in the arg
         conj = signsimp(arg.conjugate(), evaluate=False)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-21627.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-21627.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-21627.py
@@ -0,0 +1,6 @@
+from sympy import sympify
+
+
+def test_issue_21627():
+    expr = sympify("cosh(acos(-i + acosh(-g + i)))")
+    assert expr.is_zero is None

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/functions/elementary/complexes\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-21627.p
cat coverage.cover
git checkout 126f80578140e752ad5135aac77b8ff887eede3e
git apply /root/pre_state.patch
