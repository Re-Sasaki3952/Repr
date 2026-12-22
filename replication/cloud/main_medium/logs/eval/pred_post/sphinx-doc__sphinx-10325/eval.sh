#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7bdc11e87c7d86dcc2a087eccb7a7c129a473415 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7bdc11e87c7d86dcc2a087eccb7a7c129a473415
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/sphinx/ext/autodoc/__init__.py b/sphinx/ext/autodoc/__init__.py
--- a/sphinx/ext/autodoc/__init__.py
+++ b/sphinx/ext/autodoc/__init__.py
@@ -109,12 +109,14 @@ def exclude_members_option(arg: Any) -> Union[object, Set[str]]:
     return {x.strip() for x in arg.split(',') if x.strip()}
 
 
-def inherited_members_option(arg: Any) -> Union[object, Set[str]]:
+def inherited_members_option(arg: Any) -> Set[str]:
     """Used to convert the :members: option to auto directives."""
     if arg in (None, True):
-        return 'object'
+        return {'object'}
+    elif arg:
+        return set(x.strip() for x in arg.split(','))
     else:
-        return arg
+        return set()
 
 
 def member_order_option(arg: Any) -> Optional[str]:
@@ -680,9 +682,11 @@ def filter_members(self, members: ObjectMembers, want_all: bool
         ``autodoc-skip-member`` event.
         """
         def is_filtered_inherited_member(name: str, obj: Any) -> bool:
+            inherited_members = self.options.inherited_members or set()
+
             if inspect.isclass(self.object):
                 for cls in self.object.__mro__:
-                    if cls.__name__ == self.options.inherited_members and cls != self.object:
+                    if cls.__name__ in inherited_members and cls != self.object:
                         # given member is a member of specified *super class*
                         return True
                     elif name in cls.__dict__:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-10325.py b/tests/test_repro_agent_sphinx-doc__sphinx-10325.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-10325.py
@@ -0,0 +1,42 @@
+"""Regression test for autodoc inherited-members filtering."""
+
+import textwrap
+
+import pytest
+
+from .test_ext_autodoc import do_autodoc
+
+
+@pytest.mark.sphinx('html', testroot='ext-autodoc')
+def test_autodoc_inherited_members_multiple_base_classes(app, tmp_path, monkeypatch):
+    module_path = tmp_path / 'repro_multi_inherited_members.py'
+    module_path.write_text(textwrap.dedent(
+        '''\
+        class BaseOne:
+            def base_one_method(self):
+                """Method defined on BaseOne."""
+                return 'base-one'
+
+        class BaseTwo:
+            def base_two_method(self):
+                """Method defined on BaseTwo."""
+                return 'base-two'
+
+        class Derived(BaseOne, BaseTwo):
+            def own_method(self):
+                """Method defined on Derived."""
+                return 'derived'
+        '''
+    ))
+    monkeypatch.syspath_prepend(str(tmp_path))
+
+    options = {
+        'members': None,
+        'inherited-members': 'BaseOne, BaseTwo',
+        'special-members': None,
+    }
+    actual = do_autodoc(app, 'class', 'repro_multi_inherited_members.Derived', options)
+
+    assert '   .. py:method:: Derived.own_method()' in actual
+    assert '   .. py:method:: Derived.base_one_method()' not in actual
+    assert '   .. py:method:: Derived.base_two_method()' not in actual

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/ext/autodoc/__init__\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-10325.py
cat coverage.cover
git checkout 7bdc11e87c7d86dcc2a087eccb7a7c129a473415
git apply /root/pre_state.patch
