#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 0e987498b00167fdd4a08a41c852a97cb70ce8f2 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 0e987498b00167fdd4a08a41c852a97cb70ce8f2
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/printing/mathml.py b/sympy/printing/mathml.py
--- a/sympy/printing/mathml.py
+++ b/sympy/printing/mathml.py
@@ -1271,6 +1271,26 @@ def _print_Lambda(self, e):
         return x
 
 
+    def _print_tuple(self, e):
+        x = self.dom.createElement('mfenced')
+        for i in e:
+            x.appendChild(self._print(i))
+        return x
+
+
+    def _print_IndexedBase(self, e):
+        return self._print(e.label)
+
+    def _print_Indexed(self, e):
+        x = self.dom.createElement('msub')
+        x.appendChild(self._print(e.base))
+        if len(e.indices) == 1:
+            x.appendChild(self._print(e.indices[0]))
+            return x
+        x.appendChild(self._print(e.indices))
+        return x
+
+
 def mathml(expr, printer='content', **settings):
     """Returns the MathML representation of expr. If printer is presentation then
      prints Presentation MathML else prints content MathML.

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-16106.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-16106.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-16106.py
@@ -0,0 +1,13 @@
+import sympy
+from sympy.abc import a, b
+
+
+def test_mathml_indexed_base_regression():
+    expr = sympy.IndexedBase(a)[b]
+
+    # This matches the issue report exactly: printing a bare Indexed object
+    # with the default MathML printer used to raise
+    # TypeError: 'Indexed' object is not iterable
+    assert sympy.printing.mathml(expr) == (
+        '<indexed><indexedbase><ci>a</ci></indexedbase><ci>b</ci></indexed>'
+    )

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/mathml\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-16106.p
cat coverage.cover
git checkout 0e987498b00167fdd4a08a41c852a97cb70ce8f2
git apply /root/pre_state.patch
