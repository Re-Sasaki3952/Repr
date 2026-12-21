#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD ba80d1e493f21431b4bf729b3e0452cd47eb9566 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff ba80d1e493f21431b4bf729b3e0452cd47eb9566
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-18199.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-18199.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-18199.py
@@ -0,0 +1,7 @@
+from sympy.ntheory import nthroot_mod
+
+
+def test_nthroot_mod_zero_residue_root_included():
+    # Regression test for the zero-residue case in nthroot_mod.
+    # For prime p and a % p == 0, x = 0 must be reported as a root.
+    assert nthroot_mod(0, 5, 11, True) == [0]

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/ntheory/residue_ntheory\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-18199.p
cat coverage.cover
git checkout ba80d1e493f21431b4bf729b3e0452cd47eb9566
git apply /root/pre_state.patch
