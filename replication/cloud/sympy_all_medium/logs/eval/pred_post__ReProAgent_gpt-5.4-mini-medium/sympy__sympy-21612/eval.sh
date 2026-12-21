#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b4777fdcef467b7132c055f8ac2c9a5059e6a145 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b4777fdcef467b7132c055f8ac2c9a5059e6a145
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/str.py b/sympy/printing/str.py
--- a/sympy/printing/str.py
+++ b/sympy/printing/str.py
@@ -333,7 +333,7 @@ def apow(i):
                     b.append(apow(item))
                 else:
                     if (len(item.args[0].args) != 1 and
-                            isinstance(item.base, Mul)):
+                            isinstance(item.base, (Mul, Pow))):
                         # To avoid situations like #14160
                         pow_paren.append(item)
                     b.append(item.base)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-21612.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-21612.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-21612.py
@@ -0,0 +1,14 @@
+def test_latex_nested_fraction_preserves_denominator_parentheses():
+    from sympy import Mul, Pow, symbols
+
+    a, b, c = symbols("a b c")
+
+    # Construct the exact SymPy expression produced by the nested fraction
+    #   \frac{\frac{a^3+b}{c}}{\frac{1}{c^2}}
+    # The regression is in string printing: the denominator fraction must stay
+    # parenthesized when it appears as the single denominator factor.
+    numerator = Mul(a**3 + b, Pow(c, -1, evaluate=False), evaluate=False)
+    denominator = Pow(Pow(c, 2, evaluate=False), -1, evaluate=False)
+    expr = Mul(numerator, Pow(denominator, -1, evaluate=False), evaluate=False)
+
+    assert str(expr) == "((a**3 + b)/c)/(1/(c**2))"

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/str\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-21612.p
cat coverage.cover
git checkout b4777fdcef467b7132c055f8ac2c9a5059e6a145
git apply /root/pre_state.patch
