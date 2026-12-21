#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 674afc619d7f5c519b6a5393a8b0532a131e57e0 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 674afc619d7f5c519b6a5393a8b0532a131e57e0
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-13437.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-13437.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-13437.py
@@ -0,0 +1,6 @@
+from sympy import Dummy, S, bell
+
+
+def test_bell_limit_to_infinity():
+    n = Dummy('n')
+    assert bell(n).limit(n, S.Infinity) == S.Infinity

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/functions/combinatorial/numbers\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-13437.p
cat coverage.cover
git checkout 674afc619d7f5c519b6a5393a8b0532a131e57e0
git apply /root/pre_state.patch
