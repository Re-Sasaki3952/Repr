#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d57aaf064041fe52c0fa357639b069100f8b28e1 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d57aaf064041fe52c0fa357639b069100f8b28e1
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-20049.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-20049.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-20049.py
@@ -0,0 +1,13 @@
+from sympy.physics.vector import Point, ReferenceFrame, dynamicsymbols
+
+
+def test_point_vel_infers_from_position_relation():
+    N = ReferenceFrame("N")
+    q = dynamicsymbols("q")
+
+    O = Point("O")
+    O.set_vel(N, 0)
+
+    P = O.locatenew("P", q * N.x + 2 * q * N.y)
+
+    assert P.vel(N) == q.diff() * N.x + 2 * q.diff() * N.y

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/physics/vector/point\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-20049.p
cat coverage.cover
git checkout d57aaf064041fe52c0fa357639b069100f8b28e1
git apply /root/pre_state.patch
