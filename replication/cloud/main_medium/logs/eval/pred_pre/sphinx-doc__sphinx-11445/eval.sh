#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 71db08c05197545944949d5aa76cd340e7143627 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 71db08c05197545944949d5aa76cd340e7143627
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-11445.py b/tests/test_repro_agent_sphinx-doc__sphinx-11445.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-11445.py
@@ -0,0 +1,39 @@
+import pytest
+from docutils import nodes
+
+
+@pytest.mark.sphinx(
+    'html',
+    testroot='prolog',
+    freshenv=True,
+    confoverrides={
+        'rst_prolog': '.. |psf| replace:: Python Software Foundation\n',
+        'rst_epilog': '',
+    },
+)
+def test_rst_prolog_does_not_break_domain_role_heading(app):
+    (app.srcdir / 'index.rst').write_text(
+        'Welcome\n'
+        '=======\n\n'
+        '.. toctree::\n\n'
+        '   mypackage\n',
+        encoding='utf8',
+    )
+    (app.srcdir / 'mypackage.rst').write_text(
+        ':mod:`mypackage2`\n'
+        '=================\n\n'
+        'Content\n\n'
+        'Subheading\n'
+        '----------\n',
+        encoding='utf8',
+    )
+
+    app.build()
+
+    doctree = app.env.get_doctree('mypackage')
+    sections = list(doctree.findall(nodes.section))
+    assert len(sections) == 1
+    assert sections[0][0].astext() == 'mypackage2'
+
+    assert app.env.titles['mypackage'].astext() == 'mypackage2'
+    assert 'mypackage2' in app.env.tocs['index'].astext()

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/util/rst\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-11445.py
cat coverage.cover
git checkout 71db08c05197545944949d5aa76cd340e7143627
git apply /root/pre_state.patch
