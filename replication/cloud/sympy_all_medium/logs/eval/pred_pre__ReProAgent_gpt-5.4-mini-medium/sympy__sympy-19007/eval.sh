#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f9e030b57623bebdc2efa7f297c1b5ede08fcebf >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f9e030b57623bebdc2efa7f297c1b5ede08fcebf
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-19007.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-19007.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-19007.py
@@ -0,0 +1,12 @@
+from sympy import BlockMatrix, MatrixSymbol, symbols
+from sympy.matrices.expressions.matexpr import MatrixElement
+
+
+def test_blockmatrix_symbolic_index_preserves_ambiguity():
+    n, i = symbols('n i', integer=True)
+
+    A = MatrixSymbol('A', 1, 1)
+    B = MatrixSymbol('B', n, 1)
+    C = BlockMatrix([[A], [B]])
+
+    assert C[i, 0] == MatrixElement(C, i, 0)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/matrices/expressions/blockmatrix\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-19007.p
cat coverage.cover
git checkout f9e030b57623bebdc2efa7f297c1b5ede08fcebf
git apply /root/pre_state.patch
