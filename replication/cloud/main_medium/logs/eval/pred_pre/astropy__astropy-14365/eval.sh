#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7269fa3e33e8d02485a647da91a5a2a60a06af61 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7269fa3e33e8d02485a647da91a5a2a60a06af61
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test] --verbose
git apply -v - <<'EOF_114329324912'
diff --git a/astropy/tests/test_repro_agent_astropy__astropy-14365.py b/astropy/tests/test_repro_agent_astropy__astropy-14365.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/astropy/tests/test_repro_agent_astropy__astropy-14365.py
@@ -0,0 +1,17 @@
+import numpy as np
+
+from astropy.table import Table
+
+
+def test_ascii_qdp_accepts_lowercase_read_serr(tmp_path):
+    qdp_path = tmp_path / "lowercase_command.qdp"
+    qdp_path.write_text("read serr 1 2\n1 0.5 1 0.5\n")
+
+    table = Table.read(str(qdp_path), format="ascii.qdp", table_id=0)
+
+    assert table.colnames == ["col1", "col1_err", "col2", "col2_err"]
+    assert len(table) == 1
+    assert np.allclose(table["col1"], [1])
+    assert np.allclose(table["col1_err"], [0.5])
+    assert np.allclose(table["col2"], [1])
+    assert np.allclose(table["col2_err"], [0.5])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(astropy/io/ascii/qdp\.py)' -m pytest --no-header -rA  -p no:cacheprovider astropy/tests/test_repro_agent_astropy__astropy-14365.py
cat coverage.cover
git checkout 7269fa3e33e8d02485a647da91a5a2a60a06af61
git apply /root/pre_state.patch
