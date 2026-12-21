#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD eb926a1d0c1158bf43f01eaf673dc84416b5ebb1 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff eb926a1d0c1158bf43f01eaf673dc84416b5ebb1
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-20639.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-20639.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-20639.py
@@ -0,0 +1,8 @@
+from sympy import E, pi
+from sympy.printing.pretty.pretty import pretty
+
+
+def test_pretty_pi_pow_inv_e_not_root_notation():
+    expr = pi**(1 / E)
+
+    assert pretty(expr) == pretty(expr, root_notation=False)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/printing/pretty/pretty\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-20639.p
cat coverage.cover
git checkout eb926a1d0c1158bf43f01eaf673dc84416b5ebb1
git apply /root/pre_state.patch
