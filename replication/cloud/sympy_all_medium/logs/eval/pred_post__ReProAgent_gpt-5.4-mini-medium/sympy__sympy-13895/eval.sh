#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4da0b64558e9551a11a99bccc63557ba34f50c58 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4da0b64558e9551a11a99bccc63557ba34f50c58
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/core/numbers.py b/sympy/core/numbers.py
--- a/sympy/core/numbers.py
+++ b/sympy/core/numbers.py
@@ -2248,11 +2248,9 @@ def _eval_power(self, expt):
         if p is not False:
             dict = {p[0]: p[1]}
         else:
-            dict = Integer(self).factors(limit=2**15)
+            dict = Integer(b_pos).factors(limit=2**15)
 
         # now process the dict of factors
-        if self.is_negative:
-            dict[-1] = 1
         out_int = 1  # integer part
         out_rad = 1  # extracted radicals
         sqr_int = 1
@@ -2282,10 +2280,12 @@ def _eval_power(self, expt):
                     break
         for k, v in sqr_dict.items():
             sqr_int *= k**(v//sqr_gcd)
-        if sqr_int == self and out_int == 1 and out_rad == 1:
+        if sqr_int == b_pos and out_int == 1 and out_rad == 1:
             result = None
         else:
             result = out_int*out_rad*Pow(sqr_int, Rational(sqr_gcd, expt.q))
+            if self.is_negative:
+                result *= Pow(S.NegativeOne, expt)
         return result
 
     def _eval_is_prime(self):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-13895.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-13895.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-13895.py
@@ -0,0 +1,10 @@
+from sympy import N, S, Symbol, simplify
+
+
+def test_simplify_preserves_symbolic_power_equivalence():
+    x = Symbol("x")
+    e = (-x / 4 - S(1) / 12) ** x - 1
+    a = S(9) / 5
+
+    # simplify() should not rewrite this to an inequivalent branch-sensitive form.
+    assert abs(N(simplify(e).subs(x, a)) - N(e.subs(x, a))) < 1e-12

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/core/numbers\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-13895.p
cat coverage.cover
git checkout 4da0b64558e9551a11a99bccc63557ba34f50c58
git apply /root/pre_state.patch
