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
