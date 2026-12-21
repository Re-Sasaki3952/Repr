#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d9b18c518d64d0ebe8e35a98c2fb519938b9b151 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d9b18c518d64d0ebe8e35a98c2fb519938b9b151
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/monomials.py b/sympy/polys/monomials.py
--- a/sympy/polys/monomials.py
+++ b/sympy/polys/monomials.py
@@ -127,7 +127,7 @@ def itermonomials(variables, max_degrees, min_degrees=None):
                 for variable in item:
                     if variable != 1:
                         powers[variable] += 1
-                if max(powers.values()) >= min_degree:
+                if sum(powers.values()) >= min_degree:
                     monomials_list_comm.append(Mul(*item))
             yield from set(monomials_list_comm)
         else:
@@ -139,7 +139,7 @@ def itermonomials(variables, max_degrees, min_degrees=None):
                 for variable in item:
                     if variable != 1:
                         powers[variable] += 1
-                if max(powers.values()) >= min_degree:
+                if sum(powers.values()) >= min_degree:
                     monomials_list_non_comm.append(Mul(*item))
             yield from set(monomials_list_non_comm)
     else:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-21847.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-21847.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-21847.py
@@ -0,0 +1,19 @@
+from sympy import S
+from sympy.abc import x, y, z
+from sympy.polys.monomials import itermonomials
+
+
+def test_itermonomials_min_degrees_total_degree_regression():
+    expected = {
+        x**3,
+        y**3,
+        z**3,
+        x**2*y,
+        x**2*z,
+        x*y**2,
+        x*y*z,
+        x*z**2,
+        y**2*z,
+        y*z**2,
+    }
+    assert set(itermonomials([x, y, z], 3, 3)) == expected

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/polys/monomials\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-21847.p
cat coverage.cover
git checkout d9b18c518d64d0ebe8e35a98c2fb519938b9b151
git apply /root/pre_state.patch
