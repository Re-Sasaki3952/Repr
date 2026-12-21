#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b9af885473ad7e34b5b0826cb424dd26d8934670 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b9af885473ad7e34b5b0826cb424dd26d8934670
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/physics/quantum/tensorproduct.py b/sympy/physics/quantum/tensorproduct.py
--- a/sympy/physics/quantum/tensorproduct.py
+++ b/sympy/physics/quantum/tensorproduct.py
@@ -246,9 +246,12 @@ def _eval_expand_tensorproduct(self, **hints):
             if isinstance(args[i], Add):
                 for aa in args[i].args:
                     tp = TensorProduct(*args[:i] + (aa,) + args[i + 1:])
-                    if isinstance(tp, TensorProduct):
-                        tp = tp._eval_expand_tensorproduct()
-                    add_args.append(tp)
+                    c_part, nc_part = tp.args_cnc()
+                    # Check for TensorProduct object: is the one object in nc_part, if any:
+                    # (Note: any other object type to be expanded must be added here)
+                    if len(nc_part) == 1 and isinstance(nc_part[0], TensorProduct):
+                        nc_part = (nc_part[0]._eval_expand_tensorproduct(), )
+                    add_args.append(Mul(*c_part)*Mul(*nc_part))
                 break
 
         if add_args:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-24152.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-24152.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-24152.py
@@ -0,0 +1,19 @@
+from sympy.physics.quantum.operator import Operator
+from sympy.physics.quantum.tensorproduct import TensorProduct
+
+
+def test_issue_tensorproduct_expand_with_scalar_coefficients():
+    # Regression test for incomplete expansion of TensorProduct when a summed
+    # factor contains scalar coefficients.
+    U = Operator('U')
+    V = Operator('V')
+
+    expr = TensorProduct(2*U - V, U + V)
+    expected = (
+        2*TensorProduct(U, U)
+        + 2*TensorProduct(U, V)
+        - TensorProduct(V, U)
+        - TensorProduct(V, V)
+    )
+
+    assert expr.expand(tensorproduct=True) == expected

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/physics/quantum/tensorproduct\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-24152.p
cat coverage.cover
git checkout b9af885473ad7e34b5b0826cb424dd26d8934670
git apply /root/pre_state.patch
