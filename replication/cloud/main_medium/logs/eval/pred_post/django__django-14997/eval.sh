#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 0d4e575c96d408e0efb4dfd0cbfc864219776950 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 0d4e575c96d408e0efb4dfd0cbfc864219776950
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/backends/ddl_references.py b/django/db/backends/ddl_references.py
--- a/django/db/backends/ddl_references.py
+++ b/django/db/backends/ddl_references.py
@@ -212,11 +212,7 @@ def __init__(self, table, expressions, compiler, quote_value):
     def rename_table_references(self, old_table, new_table):
         if self.table != old_table:
             return
-        expressions = deepcopy(self.expressions)
-        self.columns = []
-        for col in self.compiler.query._gen_cols([expressions]):
-            col.alias = new_table
-        self.expressions = expressions
+        self.expressions = self.expressions.relabeled_clone({old_table: new_table})
         super().rename_table_references(old_table, new_table)
 
     def rename_column_references(self, table, old_column, new_column):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14997.py b/tests/test_repro_agent_django__django-14997.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14997.py
@@ -0,0 +1,47 @@
+from django.db import IntegrityError, connection, models
+from django.test import TransactionTestCase
+from django.test.utils import isolate_apps
+
+
+class ReproSQLiteUniqueConstraintAlterFieldTests(TransactionTestCase):
+    available_apps = []
+
+    @isolate_apps()
+    def test_alter_field_preserves_expression_unique_constraint(self):
+        class Tag(models.Model):
+            name = models.SlugField(help_text="The tag key.")
+            value = models.CharField(max_length=200, help_text="The tag value.")
+
+            class Meta:
+                app_label = "repro"
+                ordering = ["name", "value"]
+                constraints = [
+                    models.UniqueConstraint(
+                        models.F("name"),
+                        models.F("value"),
+                        name="unique_name_value",
+                    )
+                ]
+
+            def __str__(self):
+                return f"{self.name}={self.value}"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(Tag)
+
+        old_field = Tag._meta.get_field("value")
+        new_field = models.CharField(max_length=150, help_text="The tag value.")
+        new_field.set_attributes_from_name("value")
+        new_field.model = Tag
+
+        # SQLite should remake the table here without crashing on the
+        # expression-based unique constraint.
+        with connection.schema_editor() as editor:
+            editor.alter_field(Tag, old_field, new_field, strict=True)
+
+        Tag.objects.create(name="django", value="sqlite")
+        with self.assertRaises(IntegrityError):
+            Tag.objects.create(name="django", value="sqlite")
+
+        Tag.objects.create(name="django", value="orm")
+        self.assertEqual(Tag.objects.count(), 2)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/backends/ddl_references\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14997
cat coverage.cover
git checkout 0d4e575c96d408e0efb4dfd0cbfc864219776950
git apply /root/pre_state.patch
