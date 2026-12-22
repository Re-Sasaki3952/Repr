#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3ed7590ed411bd93b26098faab4f23619cdb2267 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3ed7590ed411bd93b26098faab4f23619cdb2267
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/sphinx/ext/napoleon/docstring.py b/sphinx/ext/napoleon/docstring.py
--- a/sphinx/ext/napoleon/docstring.py
+++ b/sphinx/ext/napoleon/docstring.py
@@ -682,7 +682,13 @@ def _parse_notes_section(self, section: str) -> List[str]:
         return self._parse_generic_section(_('Notes'), use_admonition)
 
     def _parse_other_parameters_section(self, section: str) -> List[str]:
-        return self._format_fields(_('Other Parameters'), self._consume_fields())
+        if self._config.napoleon_use_param:
+            # Allow to declare multiple parameters at once (ex: x, y: int)
+            fields = self._consume_fields(multiple=True)
+            return self._format_docutils_params(fields)
+        else:
+            fields = self._consume_fields()
+            return self._format_fields(_('Other Parameters'), fields)
 
     def _parse_parameters_section(self, section: str) -> List[str]:
         if self._config.napoleon_use_param:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-8713.py b/tests/test_repro_agent_sphinx-doc__sphinx-8713.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-8713.py
@@ -0,0 +1,34 @@
+"""Regression test for napoleon_use_param affecting Other Parameters."""
+
+from textwrap import dedent
+
+from sphinx.ext.napoleon import Config
+from sphinx.ext.napoleon.docstring import NumpyDocstring
+
+
+def test_other_parameters_honors_napoleon_use_param():
+    docstring = dedent(
+        """\
+        Parameters
+        ----------
+        x : int
+
+        Other Parameters
+        ----------------
+        y : float
+        """
+    )
+
+    actual = str(NumpyDocstring(docstring, config=Config(napoleon_use_param=True)))
+
+    expected = dedent(
+        """\
+        :param x:
+        :type x: int
+
+        :param y:
+        :type y: float
+        """
+    )
+
+    assert actual == expected

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/ext/napoleon/docstring\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-8713.py
cat coverage.cover
git checkout 3ed7590ed411bd93b26098faab4f23619cdb2267
git apply /root/pre_state.patch
