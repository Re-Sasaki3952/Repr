#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 65e86948b80262574058a94ccaae3a9b59c3faea >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 65e86948b80262574058a94ccaae3a9b59c3faea
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/core/checks/model_checks.py b/django/core/checks/model_checks.py
--- a/django/core/checks/model_checks.py
+++ b/django/core/checks/model_checks.py
@@ -4,7 +4,8 @@
 from itertools import chain
 
 from django.apps import apps
-from django.core.checks import Error, Tags, register
+from django.conf import settings
+from django.core.checks import Error, Tags, Warning, register
 
 
 @register(Tags.models)
@@ -35,14 +36,25 @@ def check_all_models(app_configs=None, **kwargs):
             indexes[model_index.name].append(model._meta.label)
         for model_constraint in model._meta.constraints:
             constraints[model_constraint.name].append(model._meta.label)
+    if settings.DATABASE_ROUTERS:
+        error_class, error_id = Warning, 'models.W035'
+        error_hint = (
+            'You have configured settings.DATABASE_ROUTERS. Verify that %s '
+            'are correctly routed to separate databases.'
+        )
+    else:
+        error_class, error_id = Error, 'models.E028'
+        error_hint = None
     for db_table, model_labels in db_table_models.items():
         if len(model_labels) != 1:
+            model_labels_str = ', '.join(model_labels)
             errors.append(
-                Error(
+                error_class(
                     "db_table '%s' is used by multiple models: %s."
-                    % (db_table, ', '.join(db_table_models[db_table])),
+                    % (db_table, model_labels_str),
                     obj=db_table,
-                    id='models.E028',
+                    hint=(error_hint % model_labels_str) if error_hint else None,
+                    id=error_id,
                 )
             )
     for index_name, model_labels in indexes.items():

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11630.py b/tests/test_repro_agent_django__django-11630.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11630.py
@@ -0,0 +1,49 @@
+from django.core import checks
+from django.db import models
+from django.test import SimpleTestCase
+from django.test.utils import isolate_apps, override_settings, override_system_checks
+
+
+class TestRouter:
+    def allow_migrate(self, db, app_label, model_name=None, **hints):
+        if app_label == 'base':
+            return db == 'default'
+        if app_label == 'app2':
+            return db == 'other'
+        return None
+
+
+class FakeAppConfig:
+    def __init__(self, label, models):
+        self.label = label
+        self._models = models
+
+    def get_models(self, include_auto_created=False, include_swapped=False):
+        return self._models
+
+
+@override_settings(DATABASE_ROUTERS=[TestRouter()])
+@override_system_checks([checks.model_checks.check_all_models])
+class DuplicateDBTableAcrossDatabasesTests(SimpleTestCase):
+    def test_same_db_table_on_different_databases_is_allowed(self):
+        with isolate_apps():
+            class ModelName(models.Model):
+                class Meta:
+                    app_label = 'base'
+                    db_table = 'table_name'
+
+            base_model = ModelName
+
+            class ModelName(models.Model):
+                class Meta:
+                    app_label = 'app2'
+                    db_table = 'table_name'
+
+            app2_model = ModelName
+
+            app_configs = [
+                FakeAppConfig('base', [base_model]),
+                FakeAppConfig('app2', [app2_model]),
+            ]
+
+            self.assertEqual(checks.run_checks(app_configs=app_configs), [])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/checks/model_checks\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11630
cat coverage.cover
git checkout 65e86948b80262574058a94ccaae3a9b59c3faea
git apply /root/pre_state.patch
