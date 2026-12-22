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
