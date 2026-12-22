#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 450d2646233c670654744d3d24330b69895bb9d2 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 450d2646233c670654744d3d24330b69895bb9d2
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-5413.py b/testing/test_repro_agent_pytest-dev__pytest-5413.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-5413.py
@@ -0,0 +1,8 @@
+import pytest
+
+
+def test_excinfo_str_preserves_multiline_exception_message():
+    with pytest.raises(LookupError) as excinfo:
+        raise LookupError("A\nB\nC")
+
+    assert "A\nB\nC" in str(excinfo)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/_code/code\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-5413.py
cat coverage.cover
git checkout 450d2646233c670654744d3d24330b69895bb9d2
git apply /root/pre_state.patch
