#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD e90702074e68e20dc8e5df5013ee3ecf22139c3e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff e90702074e68e20dc8e5df5013ee3ecf22139c3e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/pylint/reporters/text.py b/pylint/reporters/text.py
--- a/pylint/reporters/text.py
+++ b/pylint/reporters/text.py
@@ -175,7 +175,7 @@ def on_set_current_module(self, module: str, filepath: str | None) -> None:
         self._template = template
 
         # Check to see if all parameters in the template are attributes of the Message
-        arguments = re.findall(r"\{(.+?)(:.*)?\}", template)
+        arguments = re.findall(r"\{(\w+?)(:.*)?\}", template)
         for argument in arguments:
             if argument[0] not in MESSAGE_FIELDS:
                 warnings.warn(

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_pylint-dev__pylint-7993.py b/tests/test_repro_agent_pylint-dev__pylint-7993.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_pylint-dev__pylint-7993.py
@@ -0,0 +1,37 @@
+# Licensed under the GPL: https://www.gnu.org/licenses/old-licenses/gpl-2.0.html
+# For details: https://github.com/PyCQA/pylint/blob/main/LICENSE
+# Copyright (c) https://github.com/PyCQA/pylint/blob/main/CONTRIBUTORS.txt
+
+# pylint: disable=redefined-outer-name
+
+from __future__ import annotations
+
+import warnings
+from io import StringIO
+
+import pytest
+
+from pylint.reporters.text import TextReporter
+
+
+@pytest.fixture(scope="module")
+def reporter():
+    return TextReporter
+
+
+def test_custom_braces_in_msg_template_preserved(linter) -> None:
+    output = StringIO()
+    linter.reporter.out = output
+    linter.config.msg_template = '{{ "Category": "{category}" }}'
+
+    with warnings.catch_warnings(record=True) as caught:
+        warnings.simplefilter("always")
+        linter.open()
+        linter.set_current_module("my_mod")
+        linter.add_message("C0114", line=1)
+
+    assert not caught, [str(item.message) for item in caught]
+    assert output.getvalue() == (
+        "************* Module my_mod\n"
+        '{ "Category": "convention" }\n'
+    )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(pylint/reporters/text\.py)' -m pytest --no-header -rA  -p no:cacheprovider tests/test_repro_agent_pylint-dev__pylint-7993.py
cat coverage.cover
git checkout e90702074e68e20dc8e5df5013ee3ecf22139c3e
git apply /root/pre_state.patch
