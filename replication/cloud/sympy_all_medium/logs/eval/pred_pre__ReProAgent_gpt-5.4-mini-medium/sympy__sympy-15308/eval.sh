#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD fb59d703e6863ed803c98177b59197b5513332e9 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff fb59d703e6863ed803c98177b59197b5513332e9
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-15308.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-15308.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-15308.py
@@ -0,0 +1,14 @@
+from sympy import MatrixSymbol, symbols, trace, latex
+
+
+def test_trace_latex():
+    n = symbols('n')
+    A = MatrixSymbol('A', n, n)
+
+    result = latex(trace(A**2))
+
+    # Regression check: the Trace object should be rendered as LaTeX, and the
+    # inner matrix power should be printed recursively.
+    assert result != 'Trace(A**2)'
+    assert 'A^{2}' in result
+    assert result.startswith('\\')

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/latex\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-15308.p
cat coverage.cover
git checkout fb59d703e6863ed803c98177b59197b5513332e9
git apply /root/pre_state.patch
