#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f5e965947af2410ded92cfad987aaf45262ea434 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f5e965947af2410ded92cfad987aaf45262ea434
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/geometry/point.py b/sympy/geometry/point.py
--- a/sympy/geometry/point.py
+++ b/sympy/geometry/point.py
@@ -278,6 +278,10 @@ def __mul__(self, factor):
         coords = [simplify(x*factor) for x in self.args]
         return Point(coords, evaluate=False)
 
+    def __rmul__(self, factor):
+        """Multiply a factor by point's coordinates."""
+        return self.__mul__(factor)
+
     def __neg__(self):
         """Negate the point."""
         coords = [-x for x in self.args]

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-17655.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-17655.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-17655.py
@@ -0,0 +1,13 @@
+from sympy import sympify
+from sympy.geometry import Point
+
+
+def test_point_scalar_multiplication_is_commutative_in_addition():
+    point1 = Point(0, 0)
+    point2 = Point(1, 1)
+
+    expected = Point(2, 2)
+
+    assert point1 + point2 * sympify(2.0) == expected
+    assert point1 + sympify(2.0) * point2 == expected
+    assert point1 + sympify(2.0) * point2 == point1 + point2 * sympify(2.0)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/geometry/point\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-17655.p
cat coverage.cover
git checkout f5e965947af2410ded92cfad987aaf45262ea434
git apply /root/pre_state.patch
