#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD ef082ebb84f00e38af4e8880d04e8365c2766d34 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff ef082ebb84f00e38af4e8880d04e8365c2766d34
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/compiler.py b/django/db/models/sql/compiler.py
--- a/django/db/models/sql/compiler.py
+++ b/django/db/models/sql/compiler.py
@@ -32,7 +32,8 @@ def __init__(self, query, connection, using):
         self.select = None
         self.annotation_col_map = None
         self.klass_info = None
-        self.ordering_parts = re.compile(r'(.*)\s(ASC|DESC)(.*)')
+        # Multiline ordering SQL clause may appear from RawSQL.
+        self.ordering_parts = re.compile(r'^(.*)\s(ASC|DESC)(.*)', re.MULTILINE | re.DOTALL)
         self._meta_ordering = None
 
     def setup_query(self):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11001.py b/tests/test_repro_agent_django__django-11001.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11001.py
@@ -0,0 +1,38 @@
+from django.db import models
+from django.db.models.expressions import RawSQL
+from django.test import TestCase
+
+
+class MultilineRawSQLOrderByRegressionTests(TestCase):
+    def test_multiline_rawsql_order_by_clauses_are_not_deduplicated(self):
+        class ReproModel(models.Model):
+            status = models.CharField(max_length=32)
+
+            class Meta:
+                app_label = "repro_agent_django__django_11001"
+                managed = False
+
+        qs = ReproModel.objects.order_by(
+            RawSQL(
+                """
+                case when status in ('accepted', 'verification')
+                     then accepted_datetime
+                     else null end
+                """,
+                [],
+            ).desc(),
+            RawSQL(
+                """
+                case when status not in ('accepted', 'verification')
+                     then preferred_datetime
+                     else null end
+                """,
+                [],
+            ).asc(),
+        )
+
+        sql = " ".join(str(qs.query).split()).lower()
+
+        self.assertEqual(sql.count("case when"), 2)
+        self.assertIn("case when status in ('accepted', 'verification')", sql)
+        self.assertIn("case when status not in ('accepted', 'verification')", sql)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/compiler\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11001
cat coverage.cover
git checkout ef082ebb84f00e38af4e8880d04e8365c2766d34
git apply /root/pre_state.patch
