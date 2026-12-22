#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b55ebe32417e0884b6b8b3e1bc0379033aa221af >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b55ebe32417e0884b6b8b3e1bc0379033aa221af
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/expressions.py b/django/db/models/expressions.py
--- a/django/db/models/expressions.py
+++ b/django/db/models/expressions.py
@@ -1149,7 +1149,8 @@ class Subquery(BaseExpression, Combinable):
 
     def __init__(self, queryset, output_field=None, **extra):
         # Allow the usage of both QuerySet and sql.Query objects.
-        self.query = getattr(queryset, 'query', queryset)
+        self.query = getattr(queryset, 'query', queryset).clone()
+        self.query.subquery = True
         self.extra = extra
         super().__init__(output_field)
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15320.py b/tests/test_repro_agent_django__django-15320.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15320.py
@@ -0,0 +1,15 @@
+from django.contrib.contenttypes.models import ContentType
+from django.db import connection
+from django.db.models import Subquery
+from django.test import TestCase
+
+
+class SubqueryASQLRegressionTests(TestCase):
+    def test_subquery_as_sql_returns_complete_sql(self):
+        subquery = Subquery(ContentType.objects.values('pk'))
+        compiler = subquery.query.get_compiler(connection=connection)
+
+        sql, params = subquery.as_sql(compiler, connection)
+
+        self.assertTrue(sql.startswith('(SELECT'), sql)
+        self.assertEqual(params, ())

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/expressions\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15320
cat coverage.cover
git checkout b55ebe32417e0884b6b8b3e1bc0379033aa221af
git apply /root/pre_state.patch
