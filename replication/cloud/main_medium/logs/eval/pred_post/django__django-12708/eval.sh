#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 447980e72ac01da1594dd3373a03ba40b7ee6f80 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 447980e72ac01da1594dd3373a03ba40b7ee6f80
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/backends/base/schema.py b/django/db/backends/base/schema.py
--- a/django/db/backends/base/schema.py
+++ b/django/db/backends/base/schema.py
@@ -393,7 +393,12 @@ def alter_index_together(self, model, old_index_together, new_index_together):
         news = {tuple(fields) for fields in new_index_together}
         # Deleted indexes
         for fields in olds.difference(news):
-            self._delete_composed_index(model, fields, {'index': True}, self.sql_delete_index)
+            self._delete_composed_index(
+                model,
+                fields,
+                {'index': True, 'unique': False},
+                self.sql_delete_index,
+            )
         # Created indexes
         for field_names in news.difference(olds):
             fields = [model._meta.get_field(field) for field in field_names]

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12708.py b/tests/test_repro_agent_django__django-12708.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12708.py
@@ -0,0 +1,55 @@
+from django.db import connection
+from django.db.models import CharField, Model
+from django.test import TransactionTestCase, skipUnlessDBFeature
+from django.test.utils import isolate_apps
+
+
+class ReproTests(TransactionTestCase):
+    available_apps = []
+
+    def get_constraints(self, table):
+        with connection.cursor() as cursor:
+            return connection.introspection.get_constraints(cursor, table)
+
+    @skipUnlessDBFeature('allows_multiple_constraints_on_same_fields')
+    @isolate_apps()
+    def test_alter_index_together_same_fields_as_unique_together(self):
+        class ReproModel(Model):
+            field1 = CharField(max_length=10)
+            field2 = CharField(max_length=10)
+
+            class Meta:
+                app_label = 'repro_agent'
+                db_table = 'repro_agent_same_fields'
+                unique_together = (('field1', 'field2'),)
+                index_together = (('field1', 'field2'),)
+
+        with connection.schema_editor() as editor:
+            editor.create_model(ReproModel)
+
+        constraints = self.get_constraints(ReproModel._meta.db_table)
+        unique_constraints = [
+            name for name, details in constraints.items()
+            if details['columns'] == ['field1', 'field2'] and details['unique']
+        ]
+        index_constraints = [
+            name for name, details in constraints.items()
+            if details['columns'] == ['field1', 'field2'] and details['index'] and not details['unique']
+        ]
+        self.assertEqual(len(unique_constraints), 1)
+        self.assertEqual(len(index_constraints), 1)
+
+        with connection.schema_editor() as editor:
+            editor.alter_index_together(ReproModel, [('field1', 'field2')], [])
+
+        constraints = self.get_constraints(ReproModel._meta.db_table)
+        unique_constraints = [
+            name for name, details in constraints.items()
+            if details['columns'] == ['field1', 'field2'] and details['unique']
+        ]
+        index_constraints = [
+            name for name, details in constraints.items()
+            if details['columns'] == ['field1', 'field2'] and details['index'] and not details['unique']
+        ]
+        self.assertEqual(len(unique_constraints), 1)
+        self.assertEqual(len(index_constraints), 0)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/backends/base/schema\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12708
cat coverage.cover
git checkout 447980e72ac01da1594dd3373a03ba40b7ee6f80
git apply /root/pre_state.patch
