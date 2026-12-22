#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 0c42cdf0d2422f4c080e93594d5d15381d6e955e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 0c42cdf0d2422f4c080e93594d5d15381d6e955e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/base.py b/django/db/models/base.py
--- a/django/db/models/base.py
+++ b/django/db/models/base.py
@@ -1299,6 +1299,11 @@ def check(cls, **kwargs):
     def _check_default_pk(cls):
         if (
             cls._meta.pk.auto_created and
+            # Inherited PKs are checked in parents models.
+            not (
+                isinstance(cls._meta.pk, OneToOneField) and
+                cls._meta.pk.remote_field.parent_link
+            ) and
             not settings.is_overridden('DEFAULT_AUTO_FIELD') and
             not cls._meta.app_config._is_default_auto_field_overridden
         ):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13925.py b/tests/test_repro_agent_django__django-13925.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13925.py
@@ -0,0 +1,40 @@
+import sys
+from unittest import mock
+
+from django.apps import AppConfig
+from django.core import checks
+from django.db import models
+from django.test import SimpleTestCase
+from django.test.utils import isolate_apps, override_settings, override_system_checks
+
+
+def mocked_is_overridden(self, setting):
+    # Force treating DEFAULT_AUTO_FIELD='django.db.models.AutoField' as not
+    # overridden so the default primary-key system check runs.
+    return (
+        setting != 'DEFAULT_AUTO_FIELD' or
+        self.DEFAULT_AUTO_FIELD != 'django.db.models.AutoField'
+    )
+
+
+@mock.patch('django.conf.UserSettingsHolder.is_overridden', mocked_is_overridden)
+@override_settings(DEFAULT_AUTO_FIELD='django.db.models.AutoField')
+@isolate_apps(AppConfig('repro_app', sys.modules[__name__]), attr_name='apps')
+@override_system_checks([checks.model_checks.check_all_models])
+class InheritedExplicitPrimaryKeyTests(SimpleTestCase):
+    def test_inherited_explicit_primary_key_does_not_raise_w042(self):
+        class Parent(models.Model):
+            id = models.BigAutoField(primary_key=True)
+
+            class Meta:
+                app_label = 'repro_app'
+
+        class Child(Parent):
+            class Meta:
+                app_label = 'repro_app'
+
+        errors = checks.run_checks(app_configs=self.apps.get_app_configs())
+        self.assertFalse(
+            any(error.id == 'models.W042' for error in errors),
+            errors,
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/base\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13925
cat coverage.cover
git checkout 0c42cdf0d2422f4c080e93594d5d15381d6e955e
git apply /root/pre_state.patch
