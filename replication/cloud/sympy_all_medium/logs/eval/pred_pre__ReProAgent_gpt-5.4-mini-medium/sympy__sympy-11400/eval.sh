#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 8dcb12a6cf500e8738d6729ab954a261758f49ca >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 8dcb12a6cf500e8738d6729ab954a261758f49ca
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-11400.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-11400.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-11400.py
@@ -0,0 +1,7 @@
+from sympy import ccode, sinc, Piecewise, Ne, sin, symbols
+
+
+def test_ccode_sinc_rewrites_to_piecewise():
+    x = symbols('x')
+    expected = ccode(Piecewise((sin(x)/x, Ne(x, 0)), (1, True)))
+    assert ccode(sinc(x)) == expected

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/ccode\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-11400.p
cat coverage.cover
git checkout 8dcb12a6cf500e8738d6729ab954a261758f49ca
git apply /root/pre_state.patch
