#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD c61219a7ae051d2baab53f041e00592011fc550c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff c61219a7ae051d2baab53f041e00592011fc550c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16820.py b/tests/test_repro_agent_django__django-16820.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16820.py
@@ -0,0 +1,145 @@
+import importlib
+import os
+import tempfile
+import warnings
+
+from django.core.management import call_command
+from django.db import connection
+from django.db.migrations.loader import MigrationLoader
+from django.test import TestCase, override_settings
+from django.test.utils import extend_sys_path
+from django.utils.deprecation import RemovedInDjango51Warning
+
+
+class SquashMigrationsIndexTogetherRegressionTests(TestCase):
+    databases = {"default"}
+
+    def test_squashmigrations_index_together_to_indexes_removes_warning(self):
+        """
+        Squashing a migration sequence that transitions from Meta.index_together
+        to Meta.indexes should not preserve deprecated index_together metadata
+        in the squashed migration.
+        """
+        migration_1 = """\
+from django.db import migrations, models
+
+
+class Migration(migrations.Migration):
+    initial = True
+
+    dependencies = []
+
+    operations = [
+        migrations.CreateModel(
+            name="Book",
+            fields=[
+                ("id", models.AutoField(primary_key=True)),
+                ("author", models.CharField(max_length=100)),
+                ("title", models.CharField(max_length=100)),
+            ],
+            options={
+                "index_together": {("author", "title")},
+            },
+        ),
+    ]
+"""
+
+        migration_2 = """\
+from django.db import migrations, models
+
+
+class Migration(migrations.Migration):
+    dependencies = [
+        ("reproapp", "0001_initial"),
+    ]
+
+    operations = [
+        migrations.AlterModelOptions(
+            name="book",
+            options={
+                "indexes": [
+                    models.Index(
+                        fields=["author", "title"],
+                        name="book_author_title_idx",
+                    ),
+                ],
+            },
+        ),
+    ]
+"""
+
+        with tempfile.TemporaryDirectory() as temp_dir:
+            app_dir = os.path.join(temp_dir, "reproapp")
+            migrations_dir = os.path.join(app_dir, "migrations")
+            os.makedirs(migrations_dir)
+
+            with open(os.path.join(app_dir, "__init__.py"), "w", encoding="utf-8"):
+                pass
+            with open(os.path.join(app_dir, "apps.py"), "w", encoding="utf-8") as fp:
+                fp.write(
+                    "from django.apps import AppConfig\n\n"
+                    "class ReproAppConfig(AppConfig):\n"
+                    "    name = 'reproapp'\n"
+                    "    label = 'reproapp'\n"
+                )
+            with open(os.path.join(migrations_dir, "__init__.py"), "w", encoding="utf-8"):
+                pass
+
+            with extend_sys_path(temp_dir):
+                with override_settings(
+                    INSTALLED_APPS=["reproapp.apps.ReproAppConfig"],
+                    MIGRATION_MODULES={"reproapp": "reproapp.migrations"},
+                ):
+                    with open(
+                        os.path.join(migrations_dir, "0001_initial.py"),
+                        "w",
+                        encoding="utf-8",
+                    ) as fp:
+                        fp.write(migration_1)
+                    with open(
+                        os.path.join(migrations_dir, "0002_second.py"),
+                        "w",
+                        encoding="utf-8",
+                    ) as fp:
+                        fp.write(migration_2)
+
+                    importlib.invalidate_caches()
+
+                    call_command(
+                        "squashmigrations",
+                        "reproapp",
+                        "0002",
+                        interactive=False,
+                        verbosity=0,
+                        no_color=True,
+                    )
+
+                    squashed_migration_file = os.path.join(
+                        migrations_dir, "0001_squashed_0002_second.py"
+                    )
+                    self.assertTrue(os.path.exists(squashed_migration_file))
+
+                    with open(squashed_migration_file, encoding="utf-8") as fp:
+                        content = fp.read()
+
+                    self.assertIn("indexes", content)
+                    self.assertIn("models.Index(", content)
+                    self.assertNotIn("index_together", content)
+
+                    # Remove the source migrations so the loader reads only the squashed one.
+                    os.remove(os.path.join(migrations_dir, "0001_initial.py"))
+                    os.remove(os.path.join(migrations_dir, "0002_second.py"))
+                    importlib.invalidate_caches()
+
+                    with warnings.catch_warnings(record=True) as recorded:
+                        warnings.simplefilter("always")
+                        loader = MigrationLoader(connection)
+                        loader.project_state(("reproapp", "0001_squashed_0002_second"))
+
+                    self.assertFalse(
+                        any(
+                            issubclass(warning.category, RemovedInDjango51Warning)
+                            for warning in recorded
+                        ),
+                        "Squashed migration should not emit RemovedInDjango51Warning.",
+                    )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/operations/models\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16820
cat coverage.cover
git checkout c61219a7ae051d2baab53f041e00592011fc550c
git apply /root/pre_state.patch
