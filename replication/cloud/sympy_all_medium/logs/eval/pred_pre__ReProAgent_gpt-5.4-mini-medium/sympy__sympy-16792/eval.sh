#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 09786a173e7a0a488f46dd6000177c23e5d24eed >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 09786a173e7a0a488f46dd6000177c23e5d24eed
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-16792.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-16792.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-16792.py
@@ -0,0 +1,21 @@
+from sympy import MatrixSymbol
+from sympy.utilities.codegen import codegen
+
+
+def test_autowrap_cython_unused_matrix_argument_signature():
+    x = MatrixSymbol('x', 2, 1)
+
+    # Reproducer for issue sympy/sympy#16792:
+    # when an explicit MatrixSymbol argument is unused in the expression,
+    # code generation must still preserve its array/pointer signature.
+    result = codegen(
+        ('autofunc', 1.0),
+        'c',
+        'autofunc',
+        header=False,
+        empty=False,
+        argument_sequence=(x,),
+    )
+
+    source = result[0][1]
+    assert 'double autofunc(double *x)' in source

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/utilities/codegen\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-16792.p
cat coverage.cover
git checkout 09786a173e7a0a488f46dd6000177c23e5d24eed
git apply /root/pre_state.patch
