#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7ca279e33aebb60168d35e6be4ed059f4a68f2c1 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7ca279e33aebb60168d35e6be4ed059f4a68f2c1
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/sphinx/ext/autodoc/importer.py b/sphinx/ext/autodoc/importer.py
--- a/sphinx/ext/autodoc/importer.py
+++ b/sphinx/ext/autodoc/importer.py
@@ -294,24 +294,35 @@ def get_class_members(subject: Any, objpath: List[str], attrgetter: Callable
 
     try:
         for cls in getmro(subject):
+            try:
+                modname = safe_getattr(cls, '__module__')
+                qualname = safe_getattr(cls, '__qualname__')
+                analyzer = ModuleAnalyzer.for_module(modname)
+                analyzer.analyze()
+            except AttributeError:
+                qualname = None
+                analyzer = None
+            except PycodeError:
+                analyzer = None
+
             # annotation only member (ex. attr: int)
             for name in getannotations(cls):
                 name = unmangle(cls, name)
                 if name and name not in members:
-                    members[name] = ObjectMember(name, INSTANCEATTR, class_=cls)
+                    if analyzer and (qualname, name) in analyzer.attr_docs:
+                        docstring = '\n'.join(analyzer.attr_docs[qualname, name])
+                    else:
+                        docstring = None
+
+                    members[name] = ObjectMember(name, INSTANCEATTR, class_=cls,
+                                                 docstring=docstring)
 
             # append instance attributes (cf. self.attr1) if analyzer knows
-            try:
-                modname = safe_getattr(cls, '__module__')
-                qualname = safe_getattr(cls, '__qualname__')
-                analyzer = ModuleAnalyzer.for_module(modname)
-                analyzer.analyze()
+            if analyzer:
                 for (ns, name), docstring in analyzer.attr_docs.items():
                     if ns == qualname and name not in members:
                         members[name] = ObjectMember(name, INSTANCEATTR, class_=cls,
                                                      docstring='\n'.join(docstring))
-            except (AttributeError, PycodeError):
-                pass
     except AttributeError:
         pass
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-8801.py b/tests/test_repro_agent_sphinx-doc__sphinx-8801.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-8801.py
@@ -0,0 +1,56 @@
+"""
+Regression test for sphinx-doc/sphinx#8801.
+
+An inherited annotation-only attribute in a superclass should be documented
+normally by autodoc when :members: and :inherited-members: are enabled.
+"""
+
+from textwrap import dedent
+
+import pytest
+
+from .test_ext_autodoc import do_autodoc
+
+
+@pytest.mark.sphinx('html', testroot='ext-autodoc')
+def test_inherited_annotation_only_member_is_documented(app):
+    (app.srcdir / 'target' / 'repro_sphinx_8801.py').write_text(dedent('''\
+        class Foo:
+            """docstring"""
+            attr1: int  #: docstring
+
+
+        class Bar(Foo):
+            """docstring"""
+            attr2: str  #: docstring
+        '''))
+
+    actual = do_autodoc(
+        app,
+        'class',
+        'target.repro_sphinx_8801.Bar',
+        {'members': None, 'inherited-members': None},
+    )
+
+    assert list(actual) == [
+        '',
+        '.. py:class:: Bar()',
+        '   :module: target.repro_sphinx_8801',
+        '',
+        '   docstring',
+        '',
+        '',
+        '   .. py:attribute:: Bar.attr1',
+        '      :module: target.repro_sphinx_8801',
+        '      :type: int',
+        '',
+        '      docstring',
+        '',
+        '',
+        '   .. py:attribute:: Bar.attr2',
+        '      :module: target.repro_sphinx_8801',
+        '      :type: str',
+        '',
+        '      docstring',
+        '',
+    ]

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/ext/autodoc/importer\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-8801.py
cat coverage.cover
git checkout 7ca279e33aebb60168d35e6be4ed059f4a68f2c1
git apply /root/pre_state.patch
