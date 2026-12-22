#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD fee75d2aed4e58ada6567c464cfd22e89dc65f4a >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff fee75d2aed4e58ada6567c464cfd22e89dc65f4a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11742.py b/tests/test_repro_agent_django__django-11742.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11742.py
@@ -0,0 +1,24 @@
+from django.core.checks import Error
+from django.db import models
+from django.test import SimpleTestCase
+from django.test.utils import isolate_apps
+
+
+@isolate_apps('invalid_models_tests')
+class CharFieldTests(SimpleTestCase):
+
+    def test_max_length_too_small_for_choices(self):
+        class Model(models.Model):
+            field = models.CharField(max_length=2, choices=[('abc', 'ABC')])
+
+            class Meta:
+                app_label = 'invalid_models_tests'
+
+        field = Model._meta.get_field('field')
+        self.assertEqual(field.check(), [
+            Error(
+                "'max_length' is too small to fit the longest value in 'choices' (3 characters).",
+                obj=field,
+                id='fields.E009',
+            ),
+        ])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/fields/__init__\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11742
cat coverage.cover
git checkout fee75d2aed4e58ada6567c464cfd22e89dc65f4a
git apply /root/pre_state.patch
