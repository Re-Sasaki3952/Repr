#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a5917978be39d13cd90b517e1de4e7a539ffaa48 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a5917978be39d13cd90b517e1de4e7a539ffaa48
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test] --verbose
git apply -v - <<'EOF_114329324912'
diff --git a/astropy/io/ascii/rst.py b/astropy/io/ascii/rst.py
--- a/astropy/io/ascii/rst.py
+++ b/astropy/io/ascii/rst.py
@@ -27,7 +27,6 @@ def get_fixedwidth_params(self, line):
 
 
 class SimpleRSTData(FixedWidthData):
-    start_line = 3
     end_line = -1
     splitter_class = FixedWidthTwoLineDataSplitter
 
@@ -39,12 +38,29 @@ class RST(FixedWidth):
 
     Example::
 
-        ==== ===== ======
-        Col1  Col2  Col3
-        ==== ===== ======
-          1    2.3  Hello
-          2    4.5  Worlds
-        ==== ===== ======
+      >>> from astropy.table import QTable
+      >>> import astropy.units as u
+      >>> import sys
+      >>> tbl = QTable({"wave": [350, 950] * u.nm, "response": [0.7, 1.2] * u.count})
+      >>> tbl.write(sys.stdout,  format="ascii.rst")
+      ===== ========
+       wave response
+      ===== ========
+      350.0      0.7
+      950.0      1.2
+      ===== ========
+
+    Like other fixed-width formats, when writing a table you can provide ``header_rows``
+    to specify a list of table rows to output as the header.  For example::
+
+      >>> tbl.write(sys.stdout,  format="ascii.rst", header_rows=['name', 'unit'])
+      ===== ========
+       wave response
+         nm       ct
+      ===== ========
+      350.0      0.7
+      950.0      1.2
+      ===== ========
 
     Currently there is no support for reading tables which utilize continuation lines,
     or for ones which define column spans through the use of an additional
@@ -57,10 +73,15 @@ class RST(FixedWidth):
     data_class = SimpleRSTData
     header_class = SimpleRSTHeader
 
-    def __init__(self):
-        super().__init__(delimiter_pad=None, bookend=False)
+    def __init__(self, header_rows=None):
+        super().__init__(delimiter_pad=None, bookend=False, header_rows=header_rows)
 
     def write(self, lines):
         lines = super().write(lines)
-        lines = [lines[1]] + lines + [lines[1]]
+        idx = len(self.header.header_rows)
+        lines = [lines[idx]] + lines + [lines[idx]]
         return lines
+
+    def read(self, table):
+        self.data.start_line = 2 + len(self.header.header_rows)
+        return super().read(table)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/astropy/tests/test_repro_agent_astropy__astropy-14182.py b/astropy/tests/test_repro_agent_astropy__astropy-14182.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/astropy/tests/test_repro_agent_astropy__astropy-14182.py
@@ -0,0 +1,25 @@
+from io import StringIO
+
+from astropy.io import ascii
+from astropy.table import QTable
+import astropy.units as u
+
+
+def test_rst_header_rows():
+    tbl = QTable(
+        {"wave": [350, 950] * u.nm, "response": [0.7, 1.2] * u.count}
+    )
+
+    out = StringIO()
+    ascii.write(tbl, out, Writer=ascii.RST, header_rows=["name", "unit"])
+
+    expected = """\
+===== ========
+ wave response
+   nm       ct
+===== ========
+350.0      0.7
+950.0      1.2
+===== ========
+"""
+    assert out.getvalue().splitlines() == expected.splitlines()

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(astropy/io/ascii/rst\.py)' -m pytest --no-header -rA  -p no:cacheprovider astropy/tests/test_repro_agent_astropy__astropy-14182.py
cat coverage.cover
git checkout a5917978be39d13cd90b517e1de4e7a539ffaa48
git apply /root/pre_state.patch
