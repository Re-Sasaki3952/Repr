#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 6a970a8b4600eb91be25f38caed0a52269d6303d >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 6a970a8b4600eb91be25f38caed0a52269d6303d
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/query.py b/django/db/models/sql/query.py
--- a/django/db/models/sql/query.py
+++ b/django/db/models/sql/query.py
@@ -2086,7 +2086,12 @@ def add_deferred_loading(self, field_names):
             self.deferred_loading = existing.union(field_names), True
         else:
             # Remove names from the set of any existing "immediate load" names.
-            self.deferred_loading = existing.difference(field_names), False
+            if new_existing := existing.difference(field_names):
+                self.deferred_loading = new_existing, False
+            else:
+                self.clear_deferred_loading()
+                if new_only := set(field_names).difference(existing):
+                    self.deferred_loading = new_only, True
 
     def add_immediate_loading(self, field_names):
         """

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14667.py b/tests/test_repro_agent_django__django-14667.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14667.py
@@ -0,0 +1,26 @@
+from django.contrib.auth.models import Permission
+from django.contrib.contenttypes.models import ContentType
+from django.test import TestCase
+
+
+class OnlyDeferChainingRegressionTest(TestCase):
+    @classmethod
+    def setUpTestData(cls):
+        content_type = ContentType.objects.create(app_label="repro", model="thing")
+        Permission.objects.create(
+            name="Can test deferred loading",
+            content_type=content_type,
+            codename="can_test_deferred_loading",
+        )
+
+    def test_only_then_defer_last_field_behaves_like_pk_only_loading(self):
+        qs = Permission.objects.only("name").defer("name")
+        obj = qs[0]
+
+        # After the fix, removing the last immediate field should fall back to
+        # primary-key-only loading, so all non-PK fields remain deferred.
+        self.assertEqual(len(obj.get_deferred_fields()), 3)
+
+        # "name" should still be deferred, so accessing it must hit the DB.
+        with self.assertNumQueries(1):
+            self.assertEqual(obj.name, "Can test deferred loading")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/query\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14667
cat coverage.cover
git checkout 6a970a8b4600eb91be25f38caed0a52269d6303d
git apply /root/pre_state.patch
