#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3bc4240d979812bd11365ede04c028ea13fdc8c6 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3bc4240d979812bd11365ede04c028ea13fdc8c6
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12983.py b/tests/test_repro_agent_django__django-12983.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12983.py
@@ -0,0 +1,11 @@
+from django.test import SimpleTestCase
+from django.utils import text
+
+
+class SlugifyRegressionTests(SimpleTestCase):
+
+    def test_slugify_strips_leading_underscores_and_trailing_dashes(self):
+        self.assertEqual(
+            text.slugify("___This is a test ---"),
+            "this-is-a-test",
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/utils/text\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12983
cat coverage.cover
git checkout 3bc4240d979812bd11365ede04c028ea13fdc8c6
git apply /root/pre_state.patch
