#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 647480166bfe7532e8c471fef0146e3a17e6c0c9 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 647480166bfe7532e8c471fef0146e3a17e6c0c9
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/operations/models.py b/django/db/migrations/operations/models.py
--- a/django/db/migrations/operations/models.py
+++ b/django/db/migrations/operations/models.py
@@ -960,6 +960,9 @@ def database_forwards(self, app_label, schema_editor, from_state, to_state):
         else:
             from_model_state = from_state.models[app_label, self.model_name_lower]
             old_index = from_model_state.get_index_by_name(self.old_name)
+        # Don't alter when the index name is not changed.
+        if old_index.name == self.new_name:
+            return
 
         to_model_state = to_state.models[app_label, self.model_name_lower]
         new_index = to_model_state.get_index_by_name(self.new_name)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15695.py b/tests/test_repro_agent_django__django-15695.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15695.py
@@ -0,0 +1,52 @@
+from django.db import connection, migrations
+
+from migrations.test_base import OperationTestBase
+
+
+class RenameIndexUnnamedIndexRegressionTests(OperationTestBase):
+    available_apps = []
+
+    def test_rename_index_unnamed_index_backward_forward_cycle(self):
+        app_label = "test_rninui_cycle"
+        project_state = self.set_up_test_model(app_label, index_together=True)
+        table_name = f"{app_label}_pony"
+
+        def get_index_names_for_columns(columns):
+            with connection.cursor() as cursor:
+                constraints = connection.introspection.get_constraints(cursor, table_name)
+            return [
+                name
+                for name, info in constraints.items()
+                if info["index"] and not info["unique"] and info["columns"] == columns
+            ]
+
+        original_index_names = get_index_names_for_columns(["weight", "pink"])
+        self.assertEqual(
+            len(original_index_names),
+            1,
+            msg="Expected exactly one unnamed index on (weight, pink).",
+        )
+        original_index_name = original_index_names[0]
+
+        operation = migrations.RenameIndex(
+            "Pony",
+            new_name="new_pony_test_idx",
+            old_fields=("weight", "pink"),
+        )
+        new_state = project_state.clone()
+        operation.state_forwards(app_label, new_state)
+
+        with connection.schema_editor() as editor:
+            operation.database_forwards(app_label, editor, project_state, new_state)
+        self.assertIndexNameNotExists(table_name, original_index_name)
+        self.assertIndexNameExists(table_name, "new_pony_test_idx")
+
+        with connection.schema_editor() as editor:
+            operation.database_backwards(app_label, editor, new_state, project_state)
+        self.assertIndexNameExists(table_name, original_index_name)
+        self.assertIndexNameNotExists(table_name, "new_pony_test_idx")
+
+        with connection.schema_editor() as editor:
+            operation.database_forwards(app_label, editor, project_state, new_state)
+        self.assertIndexNameNotExists(table_name, original_index_name)
+        self.assertIndexNameExists(table_name, "new_pony_test_idx")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/operations/models\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15695
cat coverage.cover
git checkout 647480166bfe7532e8c471fef0146e3a17e6c0c9
git apply /root/pre_state.patch
