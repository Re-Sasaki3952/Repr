#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 361bb8f786f112ee275be136795c0b1ecefff928 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 361bb8f786f112ee275be136795c0b1ecefff928
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/executor.py b/django/db/migrations/executor.py
--- a/django/db/migrations/executor.py
+++ b/django/db/migrations/executor.py
@@ -96,8 +96,12 @@ def migrate(self, targets, plan=None, state=None, fake=False, fake_initial=False
         (un)applied and in a second step run all the database operations.
         """
         # The django_migrations table must be present to record applied
-        # migrations.
-        self.recorder.ensure_schema()
+        # migrations, but don't create it if there are no migrations to apply.
+        if plan == []:
+            if not self.recorder.has_table():
+                return self._create_project_state(with_applied_migrations=False)
+        else:
+            self.recorder.ensure_schema()
 
         if plan is None:
             plan = self.migration_plan(targets)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15252.py b/tests/test_repro_agent_django__django-15252.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15252.py
@@ -0,0 +1,47 @@
+from django.db import connections, migrations
+from django.db.migrations.executor import MigrationExecutor
+from django.db.migrations.recorder import MigrationRecorder
+from django.db.migrations.state import ProjectState
+from django.test import TransactionTestCase, override_settings
+
+
+class DefaultOnlyRouter:
+    def allow_migrate(self, db, app_label, model_name=None, **hints):
+        return db == "default"
+
+
+class MigrationRecorderRouterTests(TransactionTestCase):
+    databases = {"default", "other"}
+    available_apps = []
+
+    @override_settings(DATABASE_ROUTERS=[DefaultOnlyRouter()])
+    def test_migration_recorder_does_not_create_table_on_disallowed_database(self):
+        other = connections["other"]
+        recorder = MigrationRecorder(other)
+        migration_model = recorder.Migration
+
+        had_table = recorder.has_table()
+        if had_table:
+            with other.schema_editor() as editor:
+                editor.delete_model(migration_model)
+
+        self.assertFalse(MigrationRecorder(other).has_table())
+
+        try:
+            migration = migrations.Migration("0001_initial", "repro_app")
+            migration.operations = []
+
+            executor = MigrationExecutor(other)
+            executor.apply_migration(ProjectState(), migration)
+
+            recorder = MigrationRecorder(other)
+            self.assertFalse(
+                recorder.has_table(),
+                "django_migrations should not be created on databases where "
+                "allow_migrate() returns False.",
+            )
+            self.assertEqual(recorder.applied_migrations(), {})
+        finally:
+            if had_table and not MigrationRecorder(other).has_table():
+                with other.schema_editor() as editor:
+                    editor.create_model(migration_model)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/executor\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15252
cat coverage.cover
git checkout 361bb8f786f112ee275be136795c0b1ecefff928
git apply /root/pre_state.patch
