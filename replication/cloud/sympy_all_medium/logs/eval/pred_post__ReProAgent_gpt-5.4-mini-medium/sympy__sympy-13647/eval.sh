#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 67e3c956083d0128a621f65ee86a7dacd4f9f19f >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 67e3c956083d0128a621f65ee86a7dacd4f9f19f
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/matrices/common.py b/sympy/matrices/common.py
--- a/sympy/matrices/common.py
+++ b/sympy/matrices/common.py
@@ -86,7 +86,7 @@ def entry(i, j):
                 return self[i, j]
             elif pos <= j < pos + other.cols:
                 return other[i, j - pos]
-            return self[i, j - pos - other.cols]
+            return self[i, j - other.cols]
 
         return self._new(self.rows, self.cols + other.cols,
                          lambda i, j: entry(i, j))

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-13647.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-13647.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-13647.py
@@ -0,0 +1,20 @@
+from sympy import Matrix, eye, ones
+
+
+def test_matrix_col_insert_dense_interior_position_regression():
+    # Dense-matrix regression test for Matrix.col_insert()
+    # Inserting two columns in the middle of a 6x6 identity matrix should
+    # preserve the original columns to the right of the insertion point.
+    M = eye(6)
+    V = 2 * ones(6, 2)
+
+    expected = Matrix([
+        [1, 0, 0, 2, 2, 0, 0, 0],
+        [0, 1, 0, 2, 2, 0, 0, 0],
+        [0, 0, 1, 2, 2, 0, 0, 0],
+        [0, 0, 0, 2, 2, 1, 0, 0],
+        [0, 0, 0, 2, 2, 0, 1, 0],
+        [0, 0, 0, 2, 2, 0, 0, 1],
+    ])
+
+    assert M.col_insert(3, V) == expected

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/matrices/common\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-13647.p
cat coverage.cover
git checkout 67e3c956083d0128a621f65ee86a7dacd4f9f19f
git apply /root/pre_state.patch
