#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d232fd76a85870daf345fd8f8d617fe7802ae194 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d232fd76a85870daf345fd8f8d617fe7802ae194
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/autodetector.py b/django/db/migrations/autodetector.py
--- a/django/db/migrations/autodetector.py
+++ b/django/db/migrations/autodetector.py
@@ -927,6 +927,10 @@ def generate_altered_fields(self):
                 if remote_field_name:
                     to_field_rename_key = rename_key + (remote_field_name,)
                     if to_field_rename_key in self.renamed_fields:
+                        # Repoint both model and field name because to_field
+                        # inclusion in ForeignKey.deconstruct() is based on
+                        # both.
+                        new_field.remote_field.model = old_field.remote_field.model
                         new_field.remote_field.field_name = old_field.remote_field.field_name
                 # Handle ForeignObjects which can have multiple from_fields/to_fields.
                 from_fields = getattr(new_field, 'from_fields', None)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11910.py b/tests/test_repro_agent_django__django-11910.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11910.py
@@ -0,0 +1,76 @@
+from django.db import migrations, models
+from django.db.migrations.autodetector import MigrationAutodetector
+from django.db.migrations.questioner import MigrationQuestioner
+from django.db.migrations.state import ModelState, ProjectState
+from django.test import SimpleTestCase
+
+
+class ForeignKeyRenamePrimaryKeyTests(SimpleTestCase):
+    def make_project_state(self, model_states):
+        state = ProjectState()
+        for model_state in model_states:
+            state.add_model(model_state.clone())
+        return state
+
+    def test_rename_primary_key_does_not_generate_fk_alterfield(self):
+        """
+        Renaming a primary key should not force an unrelated ForeignKey that
+        still points at the default primary key to be serialized with a stale
+        to_field, nor should it generate an extra AlterField.
+        """
+        before = [
+            ModelState(
+                "app",
+                "ModelA",
+                [
+                    ("field_wrong", models.CharField("field1", max_length=50, primary_key=True)),
+                ],
+            ),
+            ModelState(
+                "app",
+                "ModelB",
+                [
+                    ("id", models.AutoField(primary_key=True)),
+                    (
+                        "field_fk",
+                        models.ForeignKey("app.ModelA", models.CASCADE, blank=True, null=True),
+                    ),
+                ],
+            ),
+        ]
+        after = [
+            ModelState(
+                "app",
+                "ModelA",
+                [
+                    ("field_fixed", models.CharField("field1", max_length=50, primary_key=True)),
+                ],
+            ),
+            ModelState(
+                "app",
+                "ModelB",
+                [
+                    ("id", models.AutoField(primary_key=True)),
+                    (
+                        "field_fk",
+                        models.ForeignKey("app.ModelA", models.CASCADE, blank=True, null=True),
+                    ),
+                ],
+            ),
+        ]
+
+        changes = MigrationAutodetector(
+            self.make_project_state(before),
+            self.make_project_state(after),
+            MigrationQuestioner({"ask_rename": True}),
+        )._detect_changes()
+
+        self.assertEqual(set(changes), {"app"})
+        self.assertEqual(len(changes["app"]), 1)
+
+        migration = changes["app"][0]
+        self.assertEqual(len(migration.operations), 1)
+        self.assertIsInstance(migration.operations[0], migrations.RenameField)
+        self.assertEqual(migration.operations[0].model_name, "modela")
+        self.assertEqual(migration.operations[0].old_name, "field_wrong")
+        self.assertEqual(migration.operations[0].new_name, "field_fixed")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/autodetector\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11910
cat coverage.cover
git checkout d232fd76a85870daf345fd8f8d617fe7802ae194
git apply /root/pre_state.patch
