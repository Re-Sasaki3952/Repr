#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 5d8d6275a54f2c5fb72b82383b5712c22d337634 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 5d8d6275a54f2c5fb72b82383b5712c22d337634
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/sphinx/ext/autodoc/__init__.py b/sphinx/ext/autodoc/__init__.py
--- a/sphinx/ext/autodoc/__init__.py
+++ b/sphinx/ext/autodoc/__init__.py
@@ -1702,7 +1702,8 @@ def add_directive_header(self, sig: str) -> None:
         if not self.options.annotation:
             # obtain annotation for this data
             try:
-                annotations = get_type_hints(self.parent)
+                annotations = get_type_hints(self.parent, None,
+                                             self.config.autodoc_type_aliases)
             except NameError:
                 # Failed to evaluate ForwardRef (maybe TYPE_CHECKING)
                 annotations = safe_getattr(self.parent, '__annotations__', {})
@@ -2093,7 +2094,8 @@ def add_directive_header(self, sig: str) -> None:
         if not self.options.annotation:
             # obtain type annotation for this attribute
             try:
-                annotations = get_type_hints(self.parent)
+                annotations = get_type_hints(self.parent, None,
+                                             self.config.autodoc_type_aliases)
             except NameError:
                 # Failed to evaluate ForwardRef (maybe TYPE_CHECKING)
                 annotations = safe_getattr(self.parent, '__annotations__', {})

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-8435.py b/tests/test_repro_agent_sphinx-doc__sphinx-8435.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-8435.py
@@ -0,0 +1,31 @@
+import pytest
+
+
+@pytest.mark.sphinx('text', testroot='ext-autodoc')
+def test_autodoc_type_aliases_for_data_and_attributes(app):
+    app.config.autodoc_type_aliases = {'String': 'example.MyString'}
+
+    (app.srcdir / 'example.py').write_text(
+        'from __future__ import annotations\n\n'
+        '#: module-level variable\n'
+        'var: String\n\n'
+        'class MyString:\n'
+        '    """mystring"""\n\n'
+        '    #: class attribute\n'
+        '    var: String\n'
+    )
+
+    (app.srcdir / 'index.rst').write_text(
+        '.. automodule:: example\n'
+        '   :members:\n'
+        '   :undoc-members:\n'
+    )
+
+    app.build()
+
+    output = (app.outdir / 'index.txt').read_text()
+
+    assert '.. py:data:: var' in output
+    assert '.. py:attribute:: MyString.var' in output
+    assert output.count(':type: example.MyString') == 2
+    assert ':type: String' not in output

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/ext/autodoc/__init__\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-8435.py
cat coverage.cover
git checkout 5d8d6275a54f2c5fb72b82383b5712c22d337634
git apply /root/pre_state.patch
