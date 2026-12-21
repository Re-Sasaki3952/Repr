#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 8fc63c2d71752389a44367b8ef4aba8a91af6a45 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 8fc63c2d71752389a44367b8ef4aba8a91af6a45
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/latex.py b/sympy/printing/latex.py
--- a/sympy/printing/latex.py
+++ b/sympy/printing/latex.py
@@ -740,7 +740,7 @@ def _print_Function(self, expr, exp=None):
                 len(args) == 1 and \
                 not self._needs_function_brackets(expr.args[0])
 
-            inv_trig_table = ["asin", "acos", "atan", "acot"]
+            inv_trig_table = ["asin", "acos", "atan", "acsc", "asec", "acot"]
 
             # If the function is an inverse trig function, handle the style
             if func in inv_trig_table:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-14774.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-14774.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-14774.py
@@ -0,0 +1,10 @@
+from sympy import acsc, asec, latex, symbols
+
+
+def test_latex_inv_trig_full_style_acsc_asec():
+    x = symbols('x')
+
+    assert latex(acsc(x), inv_trig_style="full") == \
+        r"\operatorname{arccsc}{\left (x \right )}"
+    assert latex(asec(x), inv_trig_style="full") == \
+        r"\operatorname{arcsec}{\left (x \right )}"

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/latex\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-14774.p
cat coverage.cover
git checkout 8fc63c2d71752389a44367b8ef4aba8a91af6a45
git apply /root/pre_state.patch
