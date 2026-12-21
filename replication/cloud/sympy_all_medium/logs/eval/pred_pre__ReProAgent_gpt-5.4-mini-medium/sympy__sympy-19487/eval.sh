#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 25fbcce5b1a4c7e3956e6062930f4a44ce95a632 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 25fbcce5b1a4c7e3956e6062930f4a44ce95a632
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-19487.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-19487.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-19487.py
@@ -0,0 +1,7 @@
+from sympy import Abs, sign, symbols
+
+
+def test_sign_rewrite_as_abs():
+    x = symbols("x", nonzero=True)
+
+    assert sign(x).rewrite(Abs) == x / Abs(x)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/functions/elementary/complexes\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-19487.p
cat coverage.cover
git checkout 25fbcce5b1a4c7e3956e6062930f4a44ce95a632
git apply /root/pre_state.patch
