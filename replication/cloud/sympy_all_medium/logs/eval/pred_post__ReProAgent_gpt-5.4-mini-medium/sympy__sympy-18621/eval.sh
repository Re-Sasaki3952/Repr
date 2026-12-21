#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b17ef6effe278d5b861d65896cc53442a6370d8f >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b17ef6effe278d5b861d65896cc53442a6370d8f
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/matrices/expressions/blockmatrix.py b/sympy/matrices/expressions/blockmatrix.py
--- a/sympy/matrices/expressions/blockmatrix.py
+++ b/sympy/matrices/expressions/blockmatrix.py
@@ -301,7 +301,7 @@ def blocks(self):
         data = [[mats[i] if i == j else ZeroMatrix(mats[i].rows, mats[j].cols)
                         for j in range(len(mats))]
                         for i in range(len(mats))]
-        return ImmutableDenseMatrix(data)
+        return ImmutableDenseMatrix(data, evaluate=False)
 
     @property
     def shape(self):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-18621.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-18621.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-18621.py
@@ -0,0 +1,8 @@
+from sympy import BlockDiagMatrix, Matrix
+
+
+def test_blockdiagmatrix_singleton_to_matrix():
+    M = Matrix([[1, 2], [3, 4]])
+    D = BlockDiagMatrix(M)
+
+    assert Matrix(D) == M

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/matrices/expressions/blockmatrix\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-18621.p
cat coverage.cover
git checkout b17ef6effe278d5b861d65896cc53442a6370d8f
git apply /root/pre_state.patch
