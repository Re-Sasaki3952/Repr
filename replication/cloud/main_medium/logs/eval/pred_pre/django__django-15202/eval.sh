#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4fd3044ca0135da903a70dfb66992293f529ecf1 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4fd3044ca0135da903a70dfb66992293f529ecf1
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15202.py b/tests/test_repro_agent_django__django-15202.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15202.py
@@ -0,0 +1,11 @@
+from django.core.exceptions import ValidationError
+from django.forms import URLField
+from django.test import SimpleTestCase
+
+
+class URLFieldTests(SimpleTestCase):
+    def test_clean_invalid_ipv6_url_raises_validationerror(self):
+        f = URLField()
+        msg = "'Enter a valid URL.'"
+        with self.assertRaisesMessage(ValidationError, msg):
+            f.run_validators('http://[a]')

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/validators\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15202
cat coverage.cover
git checkout 4fd3044ca0135da903a70dfb66992293f529ecf1
git apply /root/pre_state.patch
