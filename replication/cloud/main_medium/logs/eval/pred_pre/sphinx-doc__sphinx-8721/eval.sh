#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 82ef497a8c88f0f6e50d84520e7276bfbf65025d >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 82ef497a8c88f0f6e50d84520e7276bfbf65025d
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-8721.py b/tests/test_repro_agent_sphinx-doc__sphinx-8721.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-8721.py
@@ -0,0 +1,29 @@
+"""
+Regression test for sphinx.ext.viewcode epub handling.
+
+viewcode should not generate module pages in epub output when
+viewcode_enable_epub is left at its default value False.
+"""
+
+import xml.etree.ElementTree as ET
+
+
+def test_viewcode_does_not_generate_epub_module_pages_by_default(make_app):
+    # Build HTML first so the shared doctree environment gets populated.
+    # This mirrors the reported `make html epub` workflow.
+    html_app = make_app('html', testroot='ext-viewcode', freshenv=True)
+    html_app.build()
+
+    # Then build epub from the same source tree, reusing the cached doctrees.
+    # Before the fix, viewcode still emitted `_modules/...` pages here even
+    # though `viewcode_enable_epub` defaults to False.
+    epub_app = make_app('epub', testroot='ext-viewcode', freshenv=False)
+    epub_app.build()
+
+    opf = ET.fromstring((epub_app.outdir / 'content.opf').read_text())
+    manifest = opf.find('{http://www.idpf.org/2007/opf}manifest')
+    assert manifest is not None
+
+    hrefs = [item.get('href', '') for item in manifest]
+    assert all(not href.startswith('_modules/') for href in hrefs)
+    assert not (epub_app.outdir / '_modules').exists()

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/ext/viewcode\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-8721.py
cat coverage.cover
git checkout 82ef497a8c88f0f6e50d84520e7276bfbf65025d
git apply /root/pre_state.patch
