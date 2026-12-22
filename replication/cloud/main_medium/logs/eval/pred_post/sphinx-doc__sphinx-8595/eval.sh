#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b19bce971e82f2497d67fdacdeca8db08ae0ba56 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b19bce971e82f2497d67fdacdeca8db08ae0ba56
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/sphinx/ext/autodoc/__init__.py b/sphinx/ext/autodoc/__init__.py
--- a/sphinx/ext/autodoc/__init__.py
+++ b/sphinx/ext/autodoc/__init__.py
@@ -1074,7 +1074,7 @@ def get_module_members(self) -> Dict[str, ObjectMember]:
     def get_object_members(self, want_all: bool) -> Tuple[bool, ObjectMembers]:
         members = self.get_module_members()
         if want_all:
-            if not self.__all__:
+            if self.__all__ is None:
                 # for implicit module members, check __module__ to avoid
                 # documenting imported objects
                 return True, list(members.values())

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-8595.py b/tests/test_repro_agent_sphinx-doc__sphinx-8595.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-8595.py
@@ -0,0 +1,26 @@
+import pytest
+
+from .test_ext_autodoc import do_autodoc
+
+
+@pytest.mark.sphinx('html', testroot='ext-autodoc')
+def test_autodoc_empty_module_all_is_respected(app):
+    (app.srcdir / 'empty_all_module.py').write_text(
+        '__all__ = []\n'
+        '\n'
+        '\n'
+        'def foo():\n'
+        '    "docstring"\n'
+        '\n'
+        '\n'
+        'def bar():\n'
+        '    "docstring"\n'
+        '\n'
+        '\n'
+        'def baz():\n'
+        '    "docstring"\n'
+    )
+
+    actual = do_autodoc(app, 'module', 'empty_all_module', {'members': None})
+
+    assert [line for line in actual if 'function::' in line] == []

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/ext/autodoc/__init__\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-8595.py
cat coverage.cover
git checkout b19bce971e82f2497d67fdacdeca8db08ae0ba56
git apply /root/pre_state.patch
