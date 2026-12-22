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
