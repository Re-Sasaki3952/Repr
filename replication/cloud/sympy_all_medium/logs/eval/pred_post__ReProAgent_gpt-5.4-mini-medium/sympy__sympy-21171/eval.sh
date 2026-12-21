#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD aa22709cb7df2d7503803d4b2c0baa7aa21440b6 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff aa22709cb7df2d7503803d4b2c0baa7aa21440b6
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/latex.py b/sympy/printing/latex.py
--- a/sympy/printing/latex.py
+++ b/sympy/printing/latex.py
@@ -1968,10 +1968,12 @@ def _print_DiracDelta(self, expr, exp=None):
             tex = r"\left(%s\right)^{%s}" % (tex, exp)
         return tex
 
-    def _print_SingularityFunction(self, expr):
+    def _print_SingularityFunction(self, expr, exp=None):
         shift = self._print(expr.args[0] - expr.args[1])
         power = self._print(expr.args[2])
         tex = r"{\left\langle %s \right\rangle}^{%s}" % (shift, power)
+        if exp is not None:
+            tex = r"{\left({\langle %s \rangle}^{%s}\right)}^{%s}" % (shift, power, exp)
         return tex
 
     def _print_Heaviside(self, expr, exp=None):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-21171.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-21171.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-21171.py
@@ -0,0 +1,44 @@
+from sympy import latex, symbols
+from sympy.physics.continuum_mechanics import Beam
+
+
+def test_latex_of_beam_shear_force_with_singularity_function():
+    E = symbols("E")
+    L = symbols("L")
+    F = symbols("F")
+    B, H = symbols("B H")
+    I = B * H**3 / 12
+
+    b2 = Beam(L, E, I)
+    b2.apply_load(-F, L / 2, -1)
+    b2.apply_support(0, "fixed")
+    R0, M0 = symbols("R_0 M_0")
+    b2.solve_for_reaction_loads(R0, M0)
+
+    expected = (
+        r"F {\left\langle - \frac{L}{2} + x \right\rangle}^{0} - \left("
+        r"\frac{F {\left\langle L \right\rangle}^{-1} "
+        r"{\left\langle \frac{L}{2} \right\rangle}^{1}}"
+        r"{{\left\langle L \right\rangle}^{-1} "
+        r"{\left\langle L \right\rangle}^{1} - "
+        r"\left({\left\langle L \right\rangle}^{0}\right)^{2}} - "
+        r"\frac{F {\left\langle L \right\rangle}^{0} "
+        r"{\left\langle \frac{L}{2} \right\rangle}^{0}}"
+        r"{{\left\langle L \right\rangle}^{-1} "
+        r"{\left\langle L \right\rangle}^{1} - "
+        r"\left({\left\langle L \right\rangle}^{0}\right)^{2}}"
+        r"\right) {\left\langle x \right\rangle}^{0} - \left("
+        r"- \frac{F {\left\langle L \right\rangle}^{0} "
+        r"{\left\langle \frac{L}{2} \right\rangle}^{1}}"
+        r"{{\left\langle L \right\rangle}^{-1} "
+        r"{\left\langle L \right\rangle}^{1} - "
+        r"\left({\left\langle L \right\rangle}^{0}\right)^{2}} + "
+        r"\frac{F {\left\langle L \right\rangle}^{1} "
+        r"{\left\langle \frac{L}{2} \right\rangle}^{0}}"
+        r"{{\left\langle L \right\rangle}^{-1} "
+        r"{\left\langle L \right\rangle}^{1} - "
+        r"\left({\left\langle L \right\rangle}^{0}\right)^{2}}"
+        r"\right) {\left\langle x \right\rangle}^{-1}"
+    )
+
+    assert latex(b2.shear_force()) == expected

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/latex\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-21171.p
cat coverage.cover
git checkout aa22709cb7df2d7503803d4b2c0baa7aa21440b6
git apply /root/pre_state.patch
