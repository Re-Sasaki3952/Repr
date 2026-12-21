#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD fa9b4b140ec0eaf75a62c1111131626ef0f6f524 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff fa9b4b140ec0eaf75a62c1111131626ef0f6f524
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-23191.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-23191.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-23191.py
@@ -0,0 +1,32 @@
+# -*- coding: utf-8 -*-
+
+from sympy import cos, sin, symbols
+from sympy.printing.pretty import pretty as xpretty
+from sympy.vector import CoordSys3D
+
+
+def test_issue_23191_pretty_vector_suffix_layout():
+    def upretty(expr):
+        return xpretty(expr, use_unicode=True, wrap_line=False)
+
+    C = CoordSys3D("C")
+    _, y, _ = C.x, C.y, C.z
+    xhat = C.i
+
+    t = symbols("t")
+    ten = symbols("10", positive=True)
+
+    Bx = 2 * ten**(-4) * cos(ten**5 * t) * sin(ten**(-3) * y)
+    vecB = Bx * xhat
+
+    expected = (
+        "⎛     ⎛y_C⎞    ⎛  5  ⎞⎞    \n"
+        "⎜2⋅sin⎜───⎟⋅cos⎝10 ⋅t⎠ i_C⎟\n"
+        "⎜     ⎜  3⎟           ⎟    \n"
+        "⎜     ⎝10 ⎠           ⎟    \n"
+        "⎜─────────────────────⎟    \n"
+        "⎜           4         ⎟    \n"
+        "⎝         10          ⎠    "
+    )
+
+    assert upretty(vecB) == expected

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/pretty/pretty\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-23191.p
cat coverage.cover
git checkout fa9b4b140ec0eaf75a62c1111131626ef0f6f524
git apply /root/pre_state.patch
