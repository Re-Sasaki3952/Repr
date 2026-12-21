#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b4777fdcef467b7132c055f8ac2c9a5059e6a145 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b4777fdcef467b7132c055f8ac2c9a5059e6a145
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-21614.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-21614.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-21614.py
@@ -0,0 +1,11 @@
+from sympy import Derivative, MatrixSymbol, Symbol
+from sympy.core.kind import NumberKind
+from sympy.matrices import MatrixKind
+
+
+comm_x = Symbol('x')
+
+
+def test_Derivative_kind():
+    A = MatrixSymbol('A', 2, 2)
+    assert Derivative(A, comm_x).kind is MatrixKind(NumberKind)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/core/function\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-21614.p
cat coverage.cover
git checkout b4777fdcef467b7132c055f8ac2c9a5059e6a145
git apply /root/pre_state.patch
