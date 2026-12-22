#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 6f73eb9d90cfec684529aab48d517e3d6449ba8c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 6f73eb9d90cfec684529aab48d517e3d6449ba8c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/autodetector.py b/django/db/migrations/autodetector.py
--- a/django/db/migrations/autodetector.py
+++ b/django/db/migrations/autodetector.py
@@ -1022,8 +1022,9 @@ def generate_added_fields(self):
 
     def _generate_added_field(self, app_label, model_name, field_name):
         field = self.to_state.models[app_label, model_name].get_field(field_name)
-        # Fields that are foreignkeys/m2ms depend on stuff
-        dependencies = []
+        # Adding a field always depends at least on its removal.
+        dependencies = [(app_label, model_name, field_name, False)]
+        # Fields that are foreignkeys/m2ms depend on stuff.
         if field.remote_field and field.remote_field.model:
             dependencies.extend(
                 self._get_dependencies_for_foreign_key(

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15738.py b/tests/test_repro_agent_django__django-15738.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15738.py
@@ -0,0 +1,75 @@
+from django.db import models
+from django.db.migrations.autodetector import MigrationAutodetector
+from django.db.migrations.state import ModelState, ProjectState
+from django.test import SimpleTestCase
+
+
+class FKToManyToManyUniqueTogetherRegressionTests(SimpleTestCase):
+    def make_project_state(self, model_states):
+        state = ProjectState()
+        for model_state in model_states:
+            state.add_model(model_state.clone())
+        return state
+
+    def test_fk_to_m2m_and_remove_unique_together(self):
+        """
+        Regression test for changing a ForeignKey to a ManyToManyField while
+        removing a unique_together that includes that field.
+
+        The intended fixed behavior is a single migration with:
+        AlterUniqueTogether -> RemoveField -> AddField
+        """
+        author = ModelState(
+            "testapp",
+            "Author",
+            [
+                ("id", models.AutoField(primary_key=True)),
+            ],
+        )
+        book_before = ModelState(
+            "otherapp",
+            "Book",
+            [
+                ("id", models.AutoField(primary_key=True)),
+                (
+                    "author",
+                    models.ForeignKey("testapp.Author", models.CASCADE),
+                ),
+                ("title", models.CharField(max_length=200)),
+            ],
+            options={"unique_together": {("author", "title")}},
+        )
+        book_after = ModelState(
+            "otherapp",
+            "Book",
+            [
+                ("id", models.AutoField(primary_key=True)),
+                (
+                    "author",
+                    models.ManyToManyField("testapp.Author"),
+                ),
+                ("title", models.CharField(max_length=200)),
+            ],
+            options={"unique_together": set()},
+        )
+
+        changes = MigrationAutodetector(
+            self.make_project_state([author, book_before]),
+            self.make_project_state([author, book_after]),
+        )._detect_changes()
+
+        self.assertIn("otherapp", changes)
+        self.assertEqual(len(changes["otherapp"]), 1)
+
+        migration = changes["otherapp"][0]
+        self.assertEqual(
+            [type(operation).__name__ for operation in migration.operations],
+            ["AlterUniqueTogether", "RemoveField", "AddField"],
+        )
+        self.assertEqual(migration.operations[0].name, "book")
+        self.assertEqual(migration.operations[0].unique_together, set())
+        self.assertEqual(migration.operations[1].model_name, "book")
+        self.assertEqual(migration.operations[1].name, "author")
+        self.assertEqual(migration.operations[2].model_name, "book")
+        self.assertEqual(migration.operations[2].name, "author")
+        self.assertIsInstance(migration.operations[2].field, models.ManyToManyField)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/autodetector\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15738
cat coverage.cover
git checkout 6f73eb9d90cfec684529aab48d517e3d6449ba8c
git apply /root/pre_state.patch
