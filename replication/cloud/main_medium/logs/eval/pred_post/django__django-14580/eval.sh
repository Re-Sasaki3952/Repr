#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 36fa071d6ebd18a61c4d7f1b5c9d17106134bd44 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 36fa071d6ebd18a61c4d7f1b5c9d17106134bd44
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/serializer.py b/django/db/migrations/serializer.py
--- a/django/db/migrations/serializer.py
+++ b/django/db/migrations/serializer.py
@@ -273,7 +273,7 @@ def _format(self):
 class TypeSerializer(BaseSerializer):
     def serialize(self):
         special_cases = [
-            (models.Model, "models.Model", []),
+            (models.Model, "models.Model", ['from django.db import models']),
             (type(None), 'type(None)', []),
         ]
         for case, string, imports in special_cases:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14580.py b/tests/test_repro_agent_django__django-14580.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14580.py
@@ -0,0 +1,83 @@
+import importlib.util
+import os
+import tempfile
+from contextlib import contextmanager
+from textwrap import dedent
+
+from django.core.management import call_command
+from django.test import TestCase
+from django.test.utils import extend_sys_path
+
+
+class MigrationWriterMissingModelsImportTests(TestCase):
+    @contextmanager
+    def temporary_migration_module(self, app_label="repro_app"):
+        with tempfile.TemporaryDirectory() as temp_dir:
+            target_dir = tempfile.mkdtemp(dir=temp_dir)
+            target_migrations_dir = os.path.join(target_dir, "migrations")
+            os.makedirs(target_migrations_dir)
+
+            with open(os.path.join(target_dir, "__init__.py"), "w", encoding="utf-8"):
+                pass
+            with open(os.path.join(target_migrations_dir, "__init__.py"), "w", encoding="utf-8"):
+                pass
+
+            with extend_sys_path(temp_dir):
+                new_module = os.path.basename(target_dir) + ".migrations"
+                with self.settings(MIGRATION_MODULES={app_label: new_module}):
+                    yield target_migrations_dir
+
+    def test_makemigrations_imports_models_for_model_bases(self):
+        with tempfile.TemporaryDirectory() as temp_dir:
+            app_dir = os.path.join(temp_dir, "repro_app")
+            migrations_dir = os.path.join(app_dir, "migrations")
+            os.makedirs(migrations_dir)
+
+            with open(os.path.join(app_dir, "__init__.py"), "w", encoding="utf-8"):
+                pass
+            with open(os.path.join(migrations_dir, "__init__.py"), "w", encoding="utf-8"):
+                pass
+            with open(os.path.join(app_dir, "models.py"), "w", encoding="utf-8") as fp:
+                fp.write(
+                    dedent(
+                        """
+                        from django.db import models
+
+
+                        class MyField(models.TextField):
+                            pass
+
+
+                        class MyBaseModel(models.Model):
+                            class Meta:
+                                abstract = True
+
+
+                        class MyMixin:
+                            pass
+
+
+                        class MyModel(MyMixin, MyBaseModel):
+                            name = MyField(primary_key=True)
+                        """
+                    ).lstrip()
+                )
+
+            with extend_sys_path(temp_dir), self.settings(INSTALLED_APPS=["repro_app"]):
+                with self.temporary_migration_module(app_label="repro_app") as migration_dir:
+                    call_command("makemigrations", "repro_app", verbosity=0)
+
+                    initial_file = os.path.join(migration_dir, "0001_initial.py")
+                    self.assertTrue(os.path.exists(initial_file))
+
+                    with open(initial_file, encoding="utf-8") as fp:
+                        content = fp.read()
+
+                    self.assertIn("bases=(repro_app.models.MyMixin, models.Model)", content)
+                    self.assertIn("from django.db import migrations, models", content)
+
+                    spec = importlib.util.spec_from_file_location("repro_app_0001_initial", initial_file)
+                    self.assertIsNotNone(spec)
+                    self.assertIsNotNone(spec.loader)
+                    module = importlib.util.module_from_spec(spec)
+                    spec.loader.exec_module(module)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/serializer\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14580
cat coverage.cover
git checkout 36fa071d6ebd18a61c4d7f1b5c9d17106134bd44
git apply /root/pre_state.patch
