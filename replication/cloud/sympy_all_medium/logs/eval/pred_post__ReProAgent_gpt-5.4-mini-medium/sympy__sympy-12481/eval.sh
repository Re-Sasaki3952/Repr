#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD c807dfe7569692cad24f02a08477b70c1679a4dd >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff c807dfe7569692cad24f02a08477b70c1679a4dd
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/combinatorics/permutations.py b/sympy/combinatorics/permutations.py
--- a/sympy/combinatorics/permutations.py
+++ b/sympy/combinatorics/permutations.py
@@ -895,12 +895,8 @@ def __new__(cls, *args, **kwargs):
         # counting starts from 1.
 
         temp = flatten(args)
-        if has_dups(temp):
-            if is_cycle:
-                raise ValueError('there were repeated elements; to resolve '
-                'cycles use Cycle%s.' % ''.join([str(tuple(c)) for c in args]))
-            else:
-                raise ValueError('there were repeated elements.')
+        if has_dups(temp) and not is_cycle:
+            raise ValueError('there were repeated elements.')
         temp = set(temp)
 
         if not is_cycle and \

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-12481.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-12481.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-12481.py
@@ -0,0 +1,7 @@
+from sympy.combinatorics.permutations import Permutation
+
+
+def test_permutation_constructor_allows_non_disjoint_cycles():
+    # Regression test for issue where overlapping cycles were rejected.
+    # The cycles are applied left-to-right, so the result is the identity.
+    assert Permutation([[0, 1], [0, 1]]) == Permutation([0, 1])

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/combinatorics/permutations\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-12481.p
cat coverage.cover
git checkout c807dfe7569692cad24f02a08477b70c1679a4dd
git apply /root/pre_state.patch
