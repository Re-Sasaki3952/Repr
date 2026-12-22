#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3346b78a8a872286a245d1e77ef4718fc5e6be1a >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3346b78a8a872286a245d1e77ef4718fc5e6be1a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/lookups.py b/django/db/models/lookups.py
--- a/django/db/models/lookups.py
+++ b/django/db/models/lookups.py
@@ -262,9 +262,9 @@ def process_rhs(self, compiler, connection):
         from django.db.models.sql.query import Query
         if isinstance(self.rhs, Query):
             if self.rhs.has_limit_one():
-                # The subquery must select only the pk.
-                self.rhs.clear_select_clause()
-                self.rhs.add_fields(['pk'])
+                if not self.rhs.has_select_fields:
+                    self.rhs.clear_select_clause()
+                    self.rhs.add_fields(['pk'])
             else:
                 raise ValueError(
                     'The QuerySet value for an exact lookup must be limited to '

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11797.py b/tests/test_repro_agent_django__django-11797.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11797.py
@@ -0,0 +1,36 @@
+from unittest import mock
+
+from django.contrib.auth import get_user_model
+from django.db import connection
+from django.db.models import Max
+from django.test import TestCase
+
+
+class ExactLookupSubqueryGroupByRegressionTests(TestCase):
+    def test_exact_lookup_sliced_subquery_keeps_group_by_email(self):
+        """
+        Regression test for the sliced-subquery exact lookup bug.
+
+        The RHS subquery is an aggregate query grouped by email. When it's used
+        in an exact lookup, Django must not rewrite that subquery to select the
+        primary key and collapse GROUP BY to id/pk.
+        """
+        User = get_user_model()
+
+        inner_qs = (
+            User.objects.filter(email__isnull=True)
+            .values("email")
+            .annotate(m=Max("id"))
+            .values("m")[:1]
+        )
+
+        # Force the GROUP BY collapse optimization to be considered so the bug
+        # is exercised consistently on SQLite as well.
+        with mock.patch.object(type(connection.features), "allows_group_by_pk", True), \
+             mock.patch.object(type(connection.features), "allows_group_by_selected_pks", True):
+            sql = str(User.objects.filter(id=inner_qs).query)
+
+        self.assertIn("GROUP BY", sql)
+        self.assertIn('GROUP BY U0."email"', sql)
+        self.assertNotIn('GROUP BY U0."id"', sql)
+        self.assertNotIn('GROUP BY U0."pk"', sql)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/lookups\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11797
cat coverage.cover
git checkout 3346b78a8a872286a245d1e77ef4718fc5e6be1a
git apply /root/pre_state.patch
