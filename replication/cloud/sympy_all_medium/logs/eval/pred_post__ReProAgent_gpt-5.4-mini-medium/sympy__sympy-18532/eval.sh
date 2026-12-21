#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 74227f900b05009d4eed62e34a166228788a32ca >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 74227f900b05009d4eed62e34a166228788a32ca
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/core/basic.py b/sympy/core/basic.py
--- a/sympy/core/basic.py
+++ b/sympy/core/basic.py
@@ -503,12 +503,11 @@ def atoms(self, *types):
         if types:
             types = tuple(
                 [t if isinstance(t, type) else type(t) for t in types])
+        nodes = preorder_traversal(self)
+        if types:
+            result = {node for node in nodes if isinstance(node, types)}
         else:
-            types = (Atom,)
-        result = set()
-        for expr in preorder_traversal(self):
-            if isinstance(expr, types):
-                result.add(expr)
+            result = {node for node in nodes if not node.args}
         return result
 
     @property

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-18532.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-18532.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-18532.py
@@ -0,0 +1,13 @@
+from sympy.core.basic import Basic
+from sympy.abc import x
+
+
+def test_atoms_returns_leaf_nodes_not_just_Atom_subclasses():
+    class A(Basic):
+        pass
+
+    expr = Basic(A(), x)
+
+    # atoms() with no arguments should collect all objects with empty .args,
+    # not only instances of Atom subclasses.
+    assert expr.atoms() == {A(), x}

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/core/basic\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-18532.p
cat coverage.cover
git checkout 74227f900b05009d4eed62e34a166228788a32ca
git apply /root/pre_state.patch
