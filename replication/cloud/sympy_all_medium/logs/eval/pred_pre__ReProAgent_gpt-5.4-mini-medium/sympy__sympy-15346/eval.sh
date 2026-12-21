#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 9ef28fba5b4d6d0168237c9c005a550e6dc27d81 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 9ef28fba5b4d6d0168237c9c005a550e6dc27d81
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-15346.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-15346.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-15346.py
@@ -0,0 +1,12 @@
+from sympy import Rational, sin, cos, acos, simplify
+
+
+def test_issue_15346():
+    expr = (
+        sin(Rational(1, 50))*sin(Rational(1, 25))
+        + cos(Rational(1, 50))*cos(Rational(1, 25))
+    )
+
+    simplified = simplify(expr)
+    assert simplified == cos(Rational(1, 50))
+    assert acos(simplified) == Rational(1, 50)

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/simplify/trigsimp\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-15346.p
cat coverage.cover
git checkout 9ef28fba5b4d6d0168237c9c005a550e6dc27d81
git apply /root/pre_state.patch
