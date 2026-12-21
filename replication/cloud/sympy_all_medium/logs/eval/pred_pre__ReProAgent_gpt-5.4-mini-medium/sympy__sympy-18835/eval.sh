#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 516fa83e69caf1e68306cfc912a13f36c434d51c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 516fa83e69caf1e68306cfc912a13f36c434d51c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-18835.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-18835.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-18835.py
@@ -0,0 +1,12 @@
+from sympy.testing.pytest import raises
+from sympy.utilities.iterables import uniq
+
+
+def test_uniq_mutating_input_raises_runtimeerror():
+    f = list('THISTLE')
+
+    def iterate_and_mutate():
+        for i in uniq(f):
+            f.remove(i)
+
+    raises(RuntimeError, iterate_and_mutate)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/utilities/iterables\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-18835.p
cat coverage.cover
git checkout 516fa83e69caf1e68306cfc912a13f36c434d51c
git apply /root/pre_state.patch
