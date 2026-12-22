#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3ea1ec84cc610f7a9f4f6b354e264565254923ff >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3ea1ec84cc610f7a9f4f6b354e264565254923ff
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/sphinx/domains/std.py b/sphinx/domains/std.py
--- a/sphinx/domains/std.py
+++ b/sphinx/domains/std.py
@@ -852,8 +852,9 @@ def _resolve_numref_xref(self, env: "BuildEnvironment", fromdocname: str,
             if fignumber is None:
                 return contnode
         except ValueError:
-            logger.warning(__("no number is assigned for %s: %s"), figtype, labelid,
-                           location=node)
+            logger.warning(__("Failed to create a cross reference. Any number is not "
+                              "assigned: %s"),
+                           labelid, location=node)
             return contnode
 
         try:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-8474.py b/tests/test_repro_agent_sphinx-doc__sphinx-8474.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-8474.py
@@ -0,0 +1,18 @@
+import pytest
+
+
+@pytest.mark.sphinx(
+    'singlehtml',
+    testroot='numfig',
+    confoverrides={'numfig': True},
+)
+def test_numref_table_does_not_warn_in_singlehtml(app, warning):
+    app.build()
+
+    warnings = warning.getvalue()
+    assert 'WARNING: no number is assigned for table:' not in warnings
+
+    # The singlehtml build should still render the numbered table references.
+    html = (app.outdir / 'index.html').read_text(encoding='utf-8')
+    assert 'Table 1' in html
+    assert 'Table 2.2' in html

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/domains/std\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-8474.py
cat coverage.cover
git checkout 3ea1ec84cc610f7a9f4f6b354e264565254923ff
git apply /root/pre_state.patch
