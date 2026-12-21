#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 2c83657ff1c62fc2761b639469fdac7f7561a72a >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 2c83657ff1c62fc2761b639469fdac7f7561a72a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/solvers/polysys.py b/sympy/solvers/polysys.py
--- a/sympy/solvers/polysys.py
+++ b/sympy/solvers/polysys.py
@@ -240,6 +240,12 @@ def _solve_reduced_system(system, gens, entry=False):
 
         univariate = list(filter(_is_univariate, basis))
 
+        if len(basis) < len(gens):
+            raise NotImplementedError(filldedent('''
+                only zero-dimensional systems supported
+                (finite number of solutions)
+                '''))
+
         if len(univariate) == 1:
             f = univariate.pop()
         else:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-22005.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-22005.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-22005.py
@@ -0,0 +1,9 @@
+"""Regression test for sympy issue sympy-22005."""
+
+from sympy.abc import x, y
+from sympy.solvers.polysys import solve_poly_system
+from sympy.testing.pytest import raises
+
+
+def test_solve_poly_system_infinite_solution_request():
+    raises(NotImplementedError, lambda: solve_poly_system((y - 1,), x, y))

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/solvers/polysys\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-22005.p
cat coverage.cover
git checkout 2c83657ff1c62fc2761b639469fdac7f7561a72a
git apply /root/pre_state.patch
