#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 332d80ba8433aea41c3709fa52737ede4405072b >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 332d80ba8433aea41c3709fa52737ede4405072b
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-8627.py b/tests/test_repro_agent_sphinx-doc__sphinx-8627.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-8627.py
@@ -0,0 +1,36 @@
+import pytest
+
+
+@pytest.mark.sphinx(
+    'text',
+    testroot='ext-autodoc',
+    confoverrides={'autodoc_typehints': 'description'},
+)
+def test_autodoc_resolves_struct_struct_annotations(app, warning):
+    (app.srcdir / 'helloworld.py').write_text(
+        'import pathlib\n'
+        'import struct\n\n'
+        'def consume_struct(value: struct.Struct) -> struct.Struct:\n'
+        '    return value\n\n'
+        'def make_path() -> pathlib.Path:\n'
+        '    return pathlib.Path()\n'
+    )
+
+    (app.srcdir / 'index.rst').write_text(
+        'Hello World\n'
+        '===========\n\n'
+        '.. autofunction:: helloworld.consume_struct\n'
+        '\n'
+        '.. autofunction:: helloworld.make_path\n'
+    )
+
+    app.build()
+
+    content = (app.outdir / 'index.txt').read_text()
+
+    assert 'helloworld.consume_struct(value)' in content
+    assert 'struct.Struct' in content
+    assert 'helloworld.make_path()' in content
+    assert 'pathlib.Path' in content
+    assert '_struct.Struct' not in content
+    assert 'reference target not found: Struct' not in warning.getvalue()

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/util/typing\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-8627.py
cat coverage.cover
git checkout 332d80ba8433aea41c3709fa52737ede4405072b
git apply /root/pre_state.patch
