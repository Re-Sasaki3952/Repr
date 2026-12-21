#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a7e6f093c98a3c4783848a19fce646e32b6e0161 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a7e6f093c98a3c4783848a19fce646e32b6e0161
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/pretty/pretty.py b/sympy/printing/pretty/pretty.py
--- a/sympy/printing/pretty/pretty.py
+++ b/sympy/printing/pretty/pretty.py
@@ -564,7 +564,7 @@ def adjust(s, wid=None, how='<^>'):
                 for i in reversed(range(1, d)):
                     lines.append('%s/%s' % (' '*i, ' '*(w - i)))
                 lines.append("/" + "_"*(w - 1) + ',')
-                return d, h + more, lines, 0
+                return d, h + more, lines, more
             else:
                 w = w + more
                 d = d + more
@@ -619,7 +619,7 @@ def adjust(s, wid=None, how='<^>'):
             if first:
                 # change F baseline so it centers on the sign
                 prettyF.baseline -= d - (prettyF.height()//2 -
-                                         prettyF.baseline) - adjustment
+                                         prettyF.baseline)
                 first = False
 
             # put padding to the right
@@ -629,7 +629,11 @@ def adjust(s, wid=None, how='<^>'):
             # put the present prettyF to the right
             prettyF = prettyForm(*prettySign.right(prettyF))
 
-        prettyF.baseline = max_upper + sign_height//2
+        # adjust baseline of ascii mode sigma with an odd height so that it is
+        # exactly through the center
+        ascii_adjustment = ascii_mode if not adjustment else 0
+        prettyF.baseline = max_upper + sign_height//2 + ascii_adjustment
+
         prettyF.binding = prettyForm.MUL
         return prettyF
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-16503.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-16503.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-16503.py
@@ -0,0 +1,20 @@
+# -*- coding: utf-8 -*-
+from sympy import Sum, oo
+from sympy.abc import x
+from sympy.core.compatibility import u_decode as u
+from sympy.printing.pretty import pretty
+
+
+def test_issue_16503():
+    expr = Sum(x, (x, 1, oo)) + 3
+
+    assert pretty(expr, use_unicode=True, wrap_line=False) == u("""\
+  ∞        
+ ___       
+ ╲         
+  ╲   x + 3
+  ╱        
+ ╱         
+ ‾‾‾       
+x = 1      
+""")

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/pretty/pretty\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-16503.p
cat coverage.cover
git checkout a7e6f093c98a3c4783848a19fce646e32b6e0161
git apply /root/pre_state.patch
