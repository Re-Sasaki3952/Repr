#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b17abcb09cbcee80a90f6750e0f9b53f0247656c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b17abcb09cbcee80a90f6750e0f9b53f0247656c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/core/numbers.py b/sympy/core/numbers.py
--- a/sympy/core/numbers.py
+++ b/sympy/core/numbers.py
@@ -1678,11 +1678,7 @@ def _eval_power(self, expt):
                 if (ne is S.One):
                     return Rational(self.q, self.p)
                 if self.is_negative:
-                    if expt.q != 1:
-                        return -(S.NegativeOne)**((expt.p % expt.q) /
-                               S(expt.q))*Rational(self.q, -self.p)**ne
-                    else:
-                        return S.NegativeOne**ne*Rational(self.q, -self.p)**ne
+                    return S.NegativeOne**expt*Rational(self.q, -self.p)**ne
                 else:
                     return Rational(self.q, self.p)**ne
             if expt is S.Infinity:  # -oo already caught by test for negative
@@ -2223,11 +2219,7 @@ def _eval_power(self, expt):
             # invert base and change sign on exponent
             ne = -expt
             if self.is_negative:
-                if expt.q != 1:
-                    return -(S.NegativeOne)**((expt.p % expt.q) /
-                            S(expt.q))*Rational(1, -self)**ne
-                else:
-                    return (S.NegativeOne)**ne*Rational(1, -self)**ne
+                    return S.NegativeOne**expt*Rational(1, -self)**ne
             else:
                 return Rational(1, self.p)**ne
         # see if base is a perfect root, sqrt(4) --> 2

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-14024.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-14024.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-14024.py
@@ -0,0 +1,16 @@
+from sympy import N, Rational, Symbol, simplify
+
+
+def test_issue_14024():
+    x = Symbol('x')
+    e = (-2)**x * 2**(-x)
+    s = simplify(e)
+
+    # simplify() should not collapse this branch-sensitive expression to (-1)**x
+    assert s != (-1)**x
+
+    # The simplified expression must preserve the original numeric value
+    t = Rational(-10, 3)
+    n1 = complex(N(e.subs(x, t)))
+    n2 = complex(N(s.subs(x, t)))
+    assert abs(n1 - n2) < 1e-12

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/core/numbers\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-14024.p
cat coverage.cover
git checkout b17abcb09cbcee80a90f6750e0f9b53f0247656c
git apply /root/pre_state.patch
