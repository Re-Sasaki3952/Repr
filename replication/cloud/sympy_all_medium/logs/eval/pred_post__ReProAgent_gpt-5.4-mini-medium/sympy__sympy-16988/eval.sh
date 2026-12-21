#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD e727339af6dc22321b00f52d971cda39e4ce89fb >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff e727339af6dc22321b00f52d971cda39e4ce89fb
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/sets/sets.py b/sympy/sets/sets.py
--- a/sympy/sets/sets.py
+++ b/sympy/sets/sets.py
@@ -1260,7 +1260,7 @@ def __new__(cls, *args, **kwargs):
         evaluate = kwargs.get('evaluate', global_evaluate[0])
 
         # flatten inputs to merge intersections and iterables
-        args = _sympify(args)
+        args = list(ordered(set(_sympify(args))))
 
         # Reduce sets using known rules
         if evaluate:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-16988.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-16988.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-16988.py
@@ -0,0 +1,14 @@
+"""Regression test for duplicate Intersection operands."""
+
+from sympy import FiniteSet, Intersection, S, symbols
+
+
+x = symbols('x')
+
+
+def test_issue_16988_intersection_removes_duplicate_operands():
+    expected = Intersection(FiniteSet(1), FiniteSet(x))
+    duplicated = Intersection(FiniteSet(1), FiniteSet(1), FiniteSet(x))
+
+    assert duplicated == expected
+    assert duplicated != S.EmptySet

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/sets/sets\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-16988.p
cat coverage.cover
git checkout e727339af6dc22321b00f52d971cda39e4ce89fb
git apply /root/pre_state.patch
