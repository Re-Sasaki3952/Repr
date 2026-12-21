#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 1abbc0ac3e552cb184317194e5d5c5b9dd8fb640 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 1abbc0ac3e552cb184317194e5d5c5b9dd8fb640
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/physics/units/util.py b/sympy/physics/units/util.py
--- a/sympy/physics/units/util.py
+++ b/sympy/physics/units/util.py
@@ -4,6 +4,7 @@
 
 from sympy import Add, Mul, Pow, Tuple, sympify
 from sympy.core.compatibility import reduce, Iterable, ordered
+from sympy.matrices.common import NonInvertibleMatrixError
 from sympy.physics.units.dimensions import Dimension
 from sympy.physics.units.prefixes import Prefix
 from sympy.physics.units.quantities import Quantity
@@ -30,7 +31,11 @@ def _get_conversion_matrix_for_expr(expr, target_units, unit_system):
     camat = Matrix([[dimension_system.get_dimensional_dependencies(i, mark_dimensionless=True).get(j, 0) for i in target_dims] for j in canon_dim_units])
     exprmat = Matrix([dim_dependencies.get(k, 0) for k in canon_dim_units])
 
-    res_exponents = camat.solve_least_squares(exprmat, method=None)
+    try:
+        res_exponents = camat.solve(exprmat)
+    except NonInvertibleMatrixError:
+        return None
+
     return res_exponents
 
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-20442.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-20442.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-20442.py
@@ -0,0 +1,8 @@
+from sympy.physics.units import joule, second
+from sympy.physics.units.util import convert_to
+
+
+def test_convert_to_preserves_expression_with_orthogonal_units():
+    # Regression test for the bug where convert_to(joule*second, joule)
+    # returned joule**(7/9) instead of leaving the expression unchanged.
+    assert convert_to(joule * second, joule) == joule * second

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/physics/units/util\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-20442.p
cat coverage.cover
git checkout 1abbc0ac3e552cb184317194e5d5c5b9dd8fb640
git apply /root/pre_state.patch
