#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 748ce73479ee2cd5c861431091001cc18943c735 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 748ce73479ee2cd5c861431091001cc18943c735
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-21055.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-21055.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-21055.py
@@ -0,0 +1,6 @@
+from sympy import Q, Symbol, arg, refine
+
+
+def test_refine_arg_positive():
+    a = Symbol('a')
+    assert refine(arg(a), Q.positive(a)) == 0

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/assumptions/refine\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-21055.p
cat coverage.cover
git checkout 748ce73479ee2cd5c861431091001cc18943c735
git apply /root/pre_state.patch
