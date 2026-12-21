#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 479939f8c65c8c2908bbedc959549a257a7c0b0b >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 479939f8c65c8c2908bbedc959549a257a7c0b0b
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-12419.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-12419.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-12419.py
@@ -0,0 +1,11 @@
+from sympy import Identity, Sum, symbols
+
+
+def test_identity_total_sum():
+    i, j = symbols('i j', integer=True)
+
+    # Use a concrete identity matrix size to avoid unrelated symbolic-index
+    # validation recursion and exercise the identity-entry summation path.
+    I = Identity(3)
+
+    assert Sum(Sum(I[i, j], (i, 0, 2)), (j, 0, 2)).doit() == 3

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/matrices/expressions/matexpr\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-12419.p
cat coverage.cover
git checkout 479939f8c65c8c2908bbedc959549a257a7c0b0b
git apply /root/pre_state.patch
