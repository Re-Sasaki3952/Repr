#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d60497958f6dea7f5e25bc41e9107a6a63694d01 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d60497958f6dea7f5e25bc41e9107a6a63694d01
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-12236.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-12236.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-12236.py
@@ -0,0 +1,9 @@
+from sympy import symbols
+
+
+def test_apart_symbolic_coefficient_regression():
+    a = symbols('a', real=True)
+    t = symbols('t', real=True, negative=False)
+    bug = a * (-t + (-t + 1) * (2 * t - 1)) / (2 * t - 1)
+
+    assert bug.apart(t) == -a*t + a/2 - a/(2*(2*t - 1))

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/polys/domains/polynomialring\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-12236.p
cat coverage.cover
git checkout d60497958f6dea7f5e25bc41e9107a6a63694d01
git apply /root/pre_state.patch
