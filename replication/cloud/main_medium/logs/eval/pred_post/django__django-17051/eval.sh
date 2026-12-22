#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b7a17b0ea0a2061bae752a3a2292007d41825814 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b7a17b0ea0a2061bae752a3a2292007d41825814
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/query.py b/django/db/models/query.py
--- a/django/db/models/query.py
+++ b/django/db/models/query.py
@@ -1837,12 +1837,17 @@ def _batched_insert(
         inserted_rows = []
         bulk_return = connection.features.can_return_rows_from_bulk_insert
         for item in [objs[i : i + batch_size] for i in range(0, len(objs), batch_size)]:
-            if bulk_return and on_conflict is None:
+            if bulk_return and (
+                on_conflict is None or on_conflict == OnConflict.UPDATE
+            ):
                 inserted_rows.extend(
                     self._insert(
                         item,
                         fields=fields,
                         using=self.db,
+                        on_conflict=on_conflict,
+                        update_fields=update_fields,
+                        unique_fields=unique_fields,
                         returning_fields=self.model._meta.db_returning_fields,
                     )
                 )

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-17051.py b/tests/test_repro_agent_django__django-17051.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-17051.py
@@ -0,0 +1,50 @@
+from django.db import connection, models
+from django.test import TransactionTestCase, skipUnlessDBFeature
+
+
+class BulkCreateUpdateConflictsTests(TransactionTestCase):
+    available_apps = []
+
+    @skipUnlessDBFeature(
+        "supports_update_conflicts",
+        "supports_update_conflicts_with_target",
+        "can_return_rows_from_bulk_insert",
+    )
+    def test_bulk_create_update_conflicts_populates_pk(self):
+        class UpsertConflict(models.Model):
+            number = models.IntegerField(unique=True)
+            rank = models.IntegerField()
+            name = models.CharField(max_length=15)
+
+            class Meta:
+                app_label = "test_repro_agent_django__django_17051"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(UpsertConflict)
+        try:
+            existing = UpsertConflict.objects.create(
+                number=1,
+                rank=1,
+                name="old",
+            )
+            conflicting_object = UpsertConflict(
+                number=1,
+                rank=2,
+                name="new",
+            )
+
+            UpsertConflict.objects.bulk_create(
+                [conflicting_object],
+                update_conflicts=True,
+                update_fields=["name", "rank"],
+                unique_fields=["number"],
+            )
+
+            self.assertEqual(conflicting_object.pk, existing.pk)
+
+            existing.refresh_from_db()
+            self.assertEqual(existing.name, "new")
+            self.assertEqual(existing.rank, 2)
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(UpsertConflict)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/query\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-17051
cat coverage.cover
git checkout b7a17b0ea0a2061bae752a3a2292007d41825814
git apply /root/pre_state.patch
