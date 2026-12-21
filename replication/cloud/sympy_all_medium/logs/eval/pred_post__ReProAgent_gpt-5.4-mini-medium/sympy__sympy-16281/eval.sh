#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 41490b75f3621408e0468b0e7b6dc409601fc6ff >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 41490b75f3621408e0468b0e7b6dc409601fc6ff
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/pretty/pretty.py b/sympy/printing/pretty/pretty.py
--- a/sympy/printing/pretty/pretty.py
+++ b/sympy/printing/pretty/pretty.py
@@ -491,10 +491,9 @@ def _print_Product(self, expr):
 
         for lim in expr.limits:
             width = (func_height + 2) * 5 // 3 - 2
-            sign_lines = []
-            sign_lines.append(corner_chr + (horizontal_chr*width) + corner_chr)
-            for i in range(func_height + 1):
-                sign_lines.append(vertical_chr + (' '*width) + vertical_chr)
+            sign_lines = [horizontal_chr + corner_chr + (horizontal_chr * (width-2)) + corner_chr + horizontal_chr]
+            for _ in range(func_height + 1):
+                sign_lines.append(' ' + vertical_chr + (' ' * (width-2)) + vertical_chr + ' ')
 
             pretty_sign = stringPict('')
             pretty_sign = prettyForm(*pretty_sign.stack(*sign_lines))

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-16281.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-16281.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-16281.py
@@ -0,0 +1,23 @@
+from sympy import Product, Symbol, oo
+from sympy.printing.pretty.pretty import pretty as xpretty
+
+
+def pretty(expr, order=None):
+    return xpretty(expr, order=order, use_unicode=False, wrap_line=False)
+
+
+def upretty(expr, order=None):
+    return xpretty(expr, order=order, use_unicode=True, wrap_line=False)
+
+
+def test_pretty_product_compact_layout():
+    n = Symbol('n')
+    expr = Product(1 / n**2, (n, 1, oo))
+
+    for printer in (pretty, upretty):
+        lines = printer(expr).splitlines()
+
+        # The corrected layout should not have the extra empty bottom row
+        # inside the product sign.
+        assert len(lines) == 7
+        assert lines[-1].strip() == "n = 1"

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/pretty/pretty\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-16281.p
cat coverage.cover
git checkout 41490b75f3621408e0468b0e7b6dc409601fc6ff
git apply /root/pre_state.patch
