#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 2dfa7457f20ee187fbb09b5b6a1631da4458388c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 2dfa7457f20ee187fbb09b5b6a1631da4458388c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-13031.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-13031.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-13031.py
@@ -0,0 +1,12 @@
+from sympy import SparseMatrix
+
+
+def test_hstack_zero_row_matrices_preserve_all_widths():
+    M1 = SparseMatrix.zeros(0, 0)
+    M2 = SparseMatrix.zeros(0, 1)
+    M3 = SparseMatrix.zeros(0, 2)
+    M4 = SparseMatrix.zeros(0, 3)
+
+    result = SparseMatrix.hstack(M1, M2, M3, M4)
+
+    assert result.shape == (0, 6)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/matrices/sparse\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-13031.p
cat coverage.cover
git checkout 2dfa7457f20ee187fbb09b5b6a1631da4458388c
git apply /root/pre_state.patch
