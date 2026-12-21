#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD fb536869fb7aa28b2695ad7a3b70949926b291c4 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff fb536869fb7aa28b2695ad7a3b70949926b291c4
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-14317.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-14317.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-14317.py
@@ -0,0 +1,12 @@
+from sympy import Poly, symbols
+from sympy.printing.latex import latex
+
+
+def test_latex_Poly_monomial_order_regression():
+    a, b, c, x = symbols("a b c x")
+    p = Poly([a, 1, b, 2, c, 3], x)
+
+    assert latex(p) == (
+        r"\operatorname{Poly}{\left( a x^{5} + x^{4} + b x^{3} + 2 x^{2} + c x + 3, "
+        r"x, domain=\mathbb{Z}\left[a, b, c\right] \right)}"
+    )

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/latex\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-14317.p
cat coverage.cover
git checkout fb536869fb7aa28b2695ad7a3b70949926b291c4
git apply /root/pre_state.patch
