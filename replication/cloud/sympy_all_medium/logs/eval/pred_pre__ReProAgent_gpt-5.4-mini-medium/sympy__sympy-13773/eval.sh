#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7121bdf1facdd90d05b6994b4c2e5b2865a4638a >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7121bdf1facdd90d05b6994b4c2e5b2865a4638a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-13773.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-13773.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-13773.py
@@ -0,0 +1,9 @@
+from sympy.matrices import Matrix
+from sympy.utilities.pytest import raises
+
+
+def test_matmul_rejects_non_matrix_operand():
+    B = Matrix([[2, 3], [1, 2]])
+
+    raises(TypeError, lambda: 2 @ B)
+    raises(TypeError, lambda: B @ 2)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/matrices/common\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-13773.p
cat coverage.cover
git checkout 7121bdf1facdd90d05b6994b4c2e5b2865a4638a
git apply /root/pre_state.patch
