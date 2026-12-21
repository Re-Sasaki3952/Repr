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
diff --git a/sympy/matrices/sparse.py b/sympy/matrices/sparse.py
--- a/sympy/matrices/sparse.py
+++ b/sympy/matrices/sparse.py
@@ -985,8 +985,10 @@ def col_join(self, other):
         >>> C == A.row_insert(A.rows, Matrix(B))
         True
         """
-        if not self:
-            return type(self)(other)
+        # A null matrix can always be stacked (see  #10770)
+        if self.rows == 0 and self.cols != other.cols:
+            return self._new(0, other.cols, []).col_join(other)
+
         A, B = self, other
         if not A.cols == B.cols:
             raise ShapeError()
@@ -1191,8 +1193,10 @@ def row_join(self, other):
         >>> C == A.col_insert(A.cols, B)
         True
         """
-        if not self:
-            return type(self)(other)
+        # A null matrix can always be stacked (see  #10770)
+        if self.cols == 0 and self.rows != other.rows:
+            return self._new(other.rows, 0, []).row_join(other)
+
         A, B = self, other
         if not A.rows == B.rows:
             raise ShapeError()

EOF_114329324912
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
