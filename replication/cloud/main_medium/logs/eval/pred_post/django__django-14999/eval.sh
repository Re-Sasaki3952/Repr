#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a754b82dac511475b6276039471ccd17cc64aeb8 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a754b82dac511475b6276039471ccd17cc64aeb8
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/operations/models.py b/django/db/migrations/operations/models.py
--- a/django/db/migrations/operations/models.py
+++ b/django/db/migrations/operations/models.py
@@ -320,12 +320,13 @@ def database_forwards(self, app_label, schema_editor, from_state, to_state):
         new_model = to_state.apps.get_model(app_label, self.new_name)
         if self.allow_migrate_model(schema_editor.connection.alias, new_model):
             old_model = from_state.apps.get_model(app_label, self.old_name)
+            old_db_table = old_model._meta.db_table
+            new_db_table = new_model._meta.db_table
+            # Don't alter when a table name is not changed.
+            if old_db_table == new_db_table:
+                return
             # Move the main table
-            schema_editor.alter_db_table(
-                new_model,
-                old_model._meta.db_table,
-                new_model._meta.db_table,
-            )
+            schema_editor.alter_db_table(new_model, old_db_table, new_db_table)
             # Alter the fields pointing to us
             for related_object in old_model._meta.related_objects:
                 if related_object.related_model == old_model:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14999.py b/tests/test_repro_agent_django__django-14999.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14999.py
@@ -0,0 +1,52 @@
+from django.db import connection, migrations, models
+from django.db.migrations.state import ModelState, ProjectState
+from django.test import TransactionTestCase
+
+
+class RenameModelDbTableNoopTests(TransactionTestCase):
+    # Any non-None value avoids the test runner's "available_apps" guard.
+    # We don't depend on installed app data for this regression test.
+    available_apps = []
+
+    def test_rename_model_with_explicit_db_table_is_database_noop(self):
+        app_label = "test_rename_model_db_table_noop"
+
+        from_state = ProjectState()
+        from_state.add_model(
+            ModelState(
+                app_label,
+                "Pony",
+                fields=[
+                    ("id", models.AutoField(primary_key=True)),
+                ],
+                options={
+                    "db_table": "pony_foo",
+                },
+            )
+        )
+        from_state.add_model(
+            ModelState(
+                app_label,
+                "Rider",
+                fields=[
+                    ("id", models.AutoField(primary_key=True)),
+                    ("pony", models.ForeignKey("Pony", models.CASCADE)),
+                ],
+            )
+        )
+
+        to_state = from_state.clone()
+        operation = migrations.RenameModel("Pony", "Horse")
+        operation.state_forwards(app_label, to_state)
+
+        self.assertIn((app_label, "horse"), to_state.models)
+        self.assertNotIn((app_label, "pony"), to_state.models)
+        self.assertEqual(
+            to_state.models[(app_label, "rider")].fields["pony"].remote_field.model,
+            f"{app_label}.Horse",
+        )
+
+        with connection.schema_editor(collect_sql=True) as editor:
+            operation.database_forwards(app_label, editor, from_state, to_state)
+
+        self.assertEqual(editor.collected_sql, [])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/operations/models\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14999
cat coverage.cover
git checkout a754b82dac511475b6276039471ccd17cc64aeb8
git apply /root/pre_state.patch
