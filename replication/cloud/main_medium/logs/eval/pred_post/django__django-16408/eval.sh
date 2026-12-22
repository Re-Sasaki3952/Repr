#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD ef85b6bf0bc5a8b194f0724cf5bbedbcee402b96 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff ef85b6bf0bc5a8b194f0724cf5bbedbcee402b96
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/compiler.py b/django/db/models/sql/compiler.py
--- a/django/db/models/sql/compiler.py
+++ b/django/db/models/sql/compiler.py
@@ -1274,6 +1274,9 @@ def local_setter(final_field, obj, from_obj):
                 if from_obj:
                     final_field.remote_field.set_cached_value(from_obj, obj)
 
+            def local_setter_noop(obj, from_obj):
+                pass
+
             def remote_setter(name, obj, from_obj):
                 setattr(from_obj, name, obj)
 
@@ -1295,7 +1298,11 @@ def remote_setter(name, obj, from_obj):
                         "model": model,
                         "field": final_field,
                         "reverse": True,
-                        "local_setter": partial(local_setter, final_field),
+                        "local_setter": (
+                            partial(local_setter, final_field)
+                            if len(joins) <= 2
+                            else local_setter_noop
+                        ),
                         "remote_setter": partial(remote_setter, name),
                         "from_parent": from_parent,
                     }

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16408.py b/tests/test_repro_agent_django__django-16408.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16408.py
@@ -0,0 +1,77 @@
+from django.db import connection, models
+from django.db.models import FilteredRelation
+from django.test import TransactionTestCase
+from django.test.utils import isolate_apps
+
+
+class FilteredRelationSelectRelatedTests(TransactionTestCase):
+    available_apps = []
+
+    @isolate_apps()
+    def test_wrong_select_related(self):
+        class Tournament(models.Model):
+            name = models.CharField(max_length=30)
+
+            class Meta:
+                app_label = "known_related_objects"
+
+        class Organiser(models.Model):
+            name = models.CharField(max_length=30)
+
+            class Meta:
+                app_label = "known_related_objects"
+
+        class Pool(models.Model):
+            name = models.CharField(max_length=30)
+            tournament = models.ForeignKey(Tournament, models.CASCADE)
+            organiser = models.ForeignKey(Organiser, models.CASCADE)
+
+            class Meta:
+                app_label = "known_related_objects"
+
+        class PoolStyle(models.Model):
+            name = models.CharField(max_length=30)
+            pool = models.OneToOneField(Pool, models.CASCADE)
+
+            class Meta:
+                app_label = "known_related_objects"
+
+        with connection.schema_editor() as schema_editor:
+            schema_editor.create_model(Tournament)
+            schema_editor.create_model(Organiser)
+            schema_editor.create_model(Pool)
+            schema_editor.create_model(PoolStyle)
+
+        try:
+            tournament = Tournament.objects.create(name="Tournament 1")
+            organiser = Organiser.objects.create(name="Organiser 1")
+            pool_1 = Pool.objects.create(
+                name="Pool 1",
+                tournament=tournament,
+                organiser=organiser,
+            )
+            pool_2 = Pool.objects.create(
+                name="Pool 2",
+                tournament=tournament,
+                organiser=organiser,
+            )
+            PoolStyle.objects.create(name="PoolStyle 1", pool=pool_1)
+            PoolStyle.objects.create(name="PoolStyle 2", pool=pool_2)
+
+            with self.assertNumQueries(3):
+                poolstyles = list(
+                    PoolStyle.objects.annotate(
+                        tournament_pool=FilteredRelation("pool__tournament__pool"),
+                    ).select_related("tournament_pool", "tournament_pool__tournament")
+                )
+
+            self.assertEqual(
+                poolstyles[0].tournament_pool.tournament,
+                poolstyles[0].pool.tournament,
+            )
+        finally:
+            with connection.schema_editor() as schema_editor:
+                schema_editor.delete_model(PoolStyle)
+                schema_editor.delete_model(Pool)
+                schema_editor.delete_model(Organiser)
+                schema_editor.delete_model(Tournament)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/compiler\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16408
cat coverage.cover
git checkout ef85b6bf0bc5a8b194f0724cf5bbedbcee402b96
git apply /root/pre_state.patch
