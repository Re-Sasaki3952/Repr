#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 195e911f1dab04b8ddeacbe04b7d214aaf81bb0b >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 195e911f1dab04b8ddeacbe04b7d214aaf81bb0b
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/sphinx/ext/autodoc/typehints.py b/sphinx/ext/autodoc/typehints.py
--- a/sphinx/ext/autodoc/typehints.py
+++ b/sphinx/ext/autodoc/typehints.py
@@ -115,7 +115,15 @@ def modify_field_list(node: nodes.field_list, annotations: Dict[str, str],
         if name == 'return':
             continue
 
-        arg = arguments.get(name, {})
+        if '*' + name in arguments:
+            name = '*' + name
+            arguments.get(name)
+        elif '**' + name in arguments:
+            name = '**' + name
+            arguments.get(name)
+        else:
+            arg = arguments.get(name, {})
+
         if not arg.get('type'):
             field = nodes.field()
             field += nodes.field_name('', 'type ' + name)
@@ -167,13 +175,19 @@ def augment_descriptions_with_types(
             has_type.add('return')
 
     # Add 'type' for parameters with a description but no declared type.
-    for name in annotations:
+    for name, annotation in annotations.items():
         if name in ('return', 'returns'):
             continue
+
+        if '*' + name in has_description:
+            name = '*' + name
+        elif '**' + name in has_description:
+            name = '**' + name
+
         if name in has_description and name not in has_type:
             field = nodes.field()
             field += nodes.field_name('', 'type ' + name)
-            field += nodes.field_body('', nodes.paragraph('', annotations[name]))
+            field += nodes.field_body('', nodes.paragraph('', annotation))
             node += field
 
     # Add 'rtype' if 'return' is present and 'rtype' isn't.

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-10451.py b/tests/test_repro_agent_sphinx-doc__sphinx-10451.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-10451.py
@@ -0,0 +1,68 @@
+import pytest
+from textwrap import dedent
+
+
+@pytest.mark.sphinx(
+    'text',
+    testroot='ext-autodoc',
+    confoverrides={'autodoc_typehints': 'description'},
+)
+def test_autodoc_typehints_description_with_documented_init_star_args(app):
+    (app.srcdir / 'target' / 'repro_typehints.py').write_text(
+        'class _ClassWithDocumentedInitAndStarArgs:\n'
+        '    """Class docstring."""\n'
+        '\n'
+        '    def __init__(self, x: int, *args: int, **kwargs: int) -> None:\n'
+        '        """Init docstring.\n'
+        '\n'
+        '        :param x: Some integer\n'
+        '        :param *args: Some integer\n'
+        '        :param **kwargs: Some integer\n'
+        '        """\n',
+        encoding='utf8',
+    )
+
+    (app.srcdir / 'index.rst').write_text(
+        '.. autoclass:: target.repro_typehints._ClassWithDocumentedInitAndStarArgs\n'
+        '   :special-members: __init__\n',
+        encoding='utf8',
+    )
+
+    app.build()
+    context = (app.outdir / 'index.txt').read_text(encoding='utf8')
+
+    expected = dedent("""\
+    class target.repro_typehints._ClassWithDocumentedInitAndStarArgs(x, *args, **kwargs)
+
+       Class docstring.
+
+       Parameters:
+          * **x** (*int*) --
+
+          * ***args** (*int*) --
+
+          * ****kwargs** (*int*) --
+
+       Return type:
+          None
+
+       __init__(x, *args, **kwargs)
+
+          Init docstring.
+
+          Parameters:
+             * **x** (*int*) -- Some integer
+
+             * ***args** --
+
+               Some integer
+
+             * ****kwargs** --
+
+               Some integer
+
+          Return type:
+             None
+    """)
+
+    assert context == expected

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/ext/autodoc/typehints\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-10451.py
cat coverage.cover
git checkout 195e911f1dab04b8ddeacbe04b7d214aaf81bb0b
git apply /root/pre_state.patch
