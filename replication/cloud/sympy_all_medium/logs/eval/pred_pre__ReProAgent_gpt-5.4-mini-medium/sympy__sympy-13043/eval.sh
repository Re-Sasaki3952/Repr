#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a3389a25ec84d36f5cf04a4f2562d820f131db64 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a3389a25ec84d36f5cf04a4f2562d820f131db64
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-13043.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-13043.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-13043.py
@@ -0,0 +1,8 @@
+from sympy import Add
+from sympy.abc import x, y
+from sympy.integrals.intpoly import decompose
+
+
+def test_decompose_separate_returns_deterministic_order():
+    expr = Add(x**2, x*y, x, y, x**3*y**2, y**5, evaluate=False)
+    assert decompose(expr, True) == [x, y, x**2, y**5, x*y, x**3*y**2]

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/integrals/intpoly\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-13043.p
cat coverage.cover
git checkout a3389a25ec84d36f5cf04a4f2562d820f131db64
git apply /root/pre_state.patch
