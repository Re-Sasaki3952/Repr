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
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-14308.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-14308.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-14308.py
@@ -0,0 +1,19 @@
+# -*- coding: utf-8 -*-
+
+from sympy import pretty, symbols
+from sympy.vector import CoordSys3D
+
+
+def test_vector_pretty_printing_multiline_basis_is_centered():
+    x, y, t = symbols('x y t')
+    e = CoordSys3D('e')
+
+    got = pretty((x / y) ** t * e.j, use_unicode=True, wrap_line=False)
+    expected = "\n".join([
+        "⎛   t⎞   ",
+        "⎜⎛x⎞ ⎟   ",
+        "⎜⎜─⎟ ⎟e_j",
+        "⎝⎝y⎠ ⎠   ",
+    ])
+
+    assert got == expected

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/pretty/pretty\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-14308.p
cat coverage.cover
git checkout fb536869fb7aa28b2695ad7a3b70949926b291c4
git apply /root/pre_state.patch
