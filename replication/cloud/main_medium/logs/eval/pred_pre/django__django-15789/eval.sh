#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d4d5427571b4bf3a21c902276c2a00215c2a37cc >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d4d5427571b4bf3a21c902276c2a00215c2a37cc
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15789.py b/tests/test_repro_agent_django__django-15789.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15789.py
@@ -0,0 +1,21 @@
+import json
+
+from django.test import SimpleTestCase
+from django.utils.html import json_script
+
+
+class JsonScriptEncoderTests(SimpleTestCase):
+    def test_json_script_accepts_custom_encoder(self):
+        class Custom:
+            pass
+
+        class CustomEncoder(json.JSONEncoder):
+            def default(self, obj):
+                if isinstance(obj, Custom):
+                    return "custom"
+                return super().default(obj)
+
+        self.assertEqual(
+            json_script({"a": Custom()}, encoder=CustomEncoder),
+            '<script type="application/json">{"a": "custom"}</script>',
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/utils/html\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15789
cat coverage.cover
git checkout d4d5427571b4bf3a21c902276c2a00215c2a37cc
git apply /root/pre_state.patch
