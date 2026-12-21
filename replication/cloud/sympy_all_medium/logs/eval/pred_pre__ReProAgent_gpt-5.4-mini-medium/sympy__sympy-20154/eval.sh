#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD bdb49c4abfb35554a3c8ce761696ffff3bb837fe >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff bdb49c4abfb35554a3c8ce761696ffff3bb837fe
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-20154.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-20154.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-20154.py
@@ -0,0 +1,12 @@
+"""Regression test for partitions() dictionary reuse."""
+
+from sympy.utilities.iterables import partitions
+
+
+def test_partitions_returns_independent_dicts():
+    assert list(partitions(6, k=2)) == [
+        {2: 3},
+        {1: 2, 2: 2},
+        {1: 4, 2: 1},
+        {1: 6},
+    ]

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/utilities/iterables\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-20154.p
cat coverage.cover
git checkout bdb49c4abfb35554a3c8ce761696ffff3bb837fe
git apply /root/pre_state.patch
