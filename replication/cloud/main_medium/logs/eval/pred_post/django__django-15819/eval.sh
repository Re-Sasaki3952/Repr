#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 877c800f255ccaa7abde1fb944de45d1616f5cc9 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 877c800f255ccaa7abde1fb944de45d1616f5cc9
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/core/management/commands/inspectdb.py b/django/core/management/commands/inspectdb.py
--- a/django/core/management/commands/inspectdb.py
+++ b/django/core/management/commands/inspectdb.py
@@ -127,12 +127,14 @@ def table2model(table_name):
                     yield "# The error was: %s" % e
                     continue
 
+                model_name = table2model(table_name)
                 yield ""
                 yield ""
-                yield "class %s(models.Model):" % table2model(table_name)
-                known_models.append(table2model(table_name))
+                yield "class %s(models.Model):" % model_name
+                known_models.append(model_name)
                 used_column_names = []  # Holds column names used in the table so far
                 column_to_field_name = {}  # Maps column names to names of model fields
+                used_relations = set()  # Holds foreign relations used in the table.
                 for row in table_description:
                     comment_notes = (
                         []
@@ -186,6 +188,12 @@ def table2model(table_name):
                             field_type = "%s(%s" % (rel_type, rel_to)
                         else:
                             field_type = "%s('%s'" % (rel_type, rel_to)
+                        if rel_to in used_relations:
+                            extra_params["related_name"] = "%s_%s_set" % (
+                                model_name.lower(),
+                                att_name,
+                            )
+                        used_relations.add(rel_to)
                     else:
                         # Calling `get_field_type` to get the field type string and any
                         # additional parameters and notes.

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15819.py b/tests/test_repro_agent_django__django-15819.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15819.py
@@ -0,0 +1,41 @@
+from io import StringIO
+
+from django.core.management import call_command
+from django.db import connection
+from django.test import TestCase, skipUnlessDBFeature
+
+
+class InspectDBRelatedNameRegressionTests(TestCase):
+    @skipUnlessDBFeature("can_introspect_foreign_keys")
+    def test_inspectdb_generates_related_name_for_duplicate_foreign_keys(self):
+        table_name = "inspectdb_same_target_fk"
+
+        with connection.cursor() as cursor:
+            cursor.execute(
+                f"""
+                CREATE TABLE {table_name} (
+                    id integer PRIMARY KEY AUTOINCREMENT,
+                    left_id integer NOT NULL REFERENCES inspectdb_people(id),
+                    right_id integer NOT NULL REFERENCES inspectdb_people(id)
+                )
+                """
+            )
+
+        try:
+            out = StringIO()
+            call_command("inspectdb", table_name, stdout=out)
+            output = out.getvalue()
+
+            self.assertIn(
+                "left = models.ForeignKey('InspectdbPeople', models.DO_NOTHING, "
+                "related_name='left')",
+                output,
+            )
+            self.assertIn(
+                "right = models.ForeignKey('InspectdbPeople', models.DO_NOTHING, "
+                "related_name='right')",
+                output,
+            )
+        finally:
+            with connection.cursor() as cursor:
+                cursor.execute(f"DROP TABLE IF EXISTS {table_name}")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/management/commands/inspectdb\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15819
cat coverage.cover
git checkout 877c800f255ccaa7abde1fb944de45d1616f5cc9
git apply /root/pre_state.patch
