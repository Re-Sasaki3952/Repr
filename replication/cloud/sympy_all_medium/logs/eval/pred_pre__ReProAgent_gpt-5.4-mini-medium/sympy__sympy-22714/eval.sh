#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3ff4717b6aef6086e78f01cdfa06f64ae23aed7e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3ff4717b6aef6086e78f01cdfa06f64ae23aed7e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-22714.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-22714.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-22714.py
@@ -0,0 +1,8 @@
+from sympy.core.parameters import evaluate
+from sympy.core.singleton import S
+from sympy.geometry.point import Point2D
+
+
+def test_issue_22714():
+    with evaluate(False):
+        assert S('Point2D(Integer(1),Integer(2))') == Point2D(1, 2)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/geometry/point\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-22714.p
cat coverage.cover
git checkout 3ff4717b6aef6086e78f01cdfa06f64ae23aed7e
git apply /root/pre_state.patch
