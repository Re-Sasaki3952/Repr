#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 9ef28fba5b4d6d0168237c9c005a550e6dc27d81 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 9ef28fba5b4d6d0168237c9c005a550e6dc27d81
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-15345.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-15345.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-15345.py
@@ -0,0 +1,6 @@
+from sympy import Max, symbols, mathematica_code as mcode
+
+
+def test_mathematica_code_max():
+    x = symbols('x')
+    assert mcode(Max(x, 2)) == "Max[2, x]"

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/mathematica\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-15345.p
cat coverage.cover
git checkout 9ef28fba5b4d6d0168237c9c005a550e6dc27d81
git apply /root/pre_state.patch
