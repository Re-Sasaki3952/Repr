#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD e0ef1da13e2ab2a77866c05246f73c871ca9388c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff e0ef1da13e2ab2a77866c05246f73c871ca9388c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-19254.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-19254.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-19254.py
@@ -0,0 +1,10 @@
+from sympy.polys.rings import ring
+from sympy.polys.domains import ZZ
+
+
+def test_knuth_cohen_bound_replaces_mignotte_bound():
+    R, x = ring("x", ZZ)
+    assert R.dup_zz_mignotte_bound(2*x**2 + 3*x + 4) < 32
+
+    R, x, y = ring("x,y", ZZ)
+    assert R.dmp_zz_mignotte_bound(2*x**2 + 3*x + 4) < 32

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/polys/factortools\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-19254.p
cat coverage.cover
git checkout e0ef1da13e2ab2a77866c05246f73c871ca9388c
git apply /root/pre_state.patch
