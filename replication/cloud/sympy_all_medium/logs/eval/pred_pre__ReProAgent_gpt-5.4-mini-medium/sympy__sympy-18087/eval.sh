#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 9da013ad0ddc3cd96fe505f2e47c63e372040916 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 9da013ad0ddc3cd96fe505f2e47c63e372040916
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-18087.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-18087.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-18087.py
@@ -0,0 +1,8 @@
+from sympy import Symbol, cos, sin, sqrt, trigsimp
+
+
+def test_trigsimp_cos_plus_sqrt_of_sin_squared_regression():
+    x = Symbol('x')
+    expr = cos(x) + sqrt(sin(x)**2)
+
+    assert trigsimp(expr) == expr

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/core/exprtools\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-18087.p
cat coverage.cover
git checkout 9da013ad0ddc3cd96fe505f2e47c63e372040916
git apply /root/pre_state.patch
