#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f9fe062de5fc0896d6bbbf3f260b5c44473b3c77 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f9fe062de5fc0896d6bbbf3f260b5c44473b3c77
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/operations/fields.py b/django/db/migrations/operations/fields.py
--- a/django/db/migrations/operations/fields.py
+++ b/django/db/migrations/operations/fields.py
@@ -247,9 +247,9 @@ def migration_name_fragment(self):
         return "alter_%s_%s" % (self.model_name_lower, self.name_lower)
 
     def reduce(self, operation, app_label):
-        if isinstance(operation, RemoveField) and self.is_same_field_operation(
-            operation
-        ):
+        if isinstance(
+            operation, (AlterField, RemoveField)
+        ) and self.is_same_field_operation(operation):
             return [operation]
         elif (
             isinstance(operation, RenameField)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16595.py b/tests/test_repro_agent_django__django-16595.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16595.py
@@ -0,0 +1,58 @@
+from django.db import migrations, models
+from django.db.migrations.optimizer import MigrationOptimizer
+from django.db.migrations.serializer import serializer_factory
+from django.test import SimpleTestCase
+
+
+class OptimizerTests(SimpleTestCase):
+    def optimize(self, operations, app_label):
+        optimizer = MigrationOptimizer()
+        return optimizer.optimize(operations, app_label), optimizer._iterations
+
+    def serialize(self, value):
+        return serializer_factory(value).serialize()[0]
+
+    def assertOptimizesTo(self, operations, expected, app_label="books"):
+        result, _ = self.optimize(operations, app_label)
+        self.assertEqual(
+            [self.serialize(operation) for operation in expected],
+            [self.serialize(operation) for operation in result],
+        )
+
+    def test_consecutive_alter_field_operations_collapse_to_last(self):
+        self.assertOptimizesTo(
+            [
+                migrations.AlterField(
+                    "Book",
+                    "title",
+                    models.CharField(max_length=256, null=True),
+                ),
+                migrations.AlterField(
+                    "Book",
+                    "title",
+                    models.CharField(max_length=128, null=True),
+                ),
+                migrations.AlterField(
+                    "Book",
+                    "title",
+                    models.CharField(
+                        max_length=128,
+                        null=True,
+                        help_text="help",
+                        default=None,
+                    ),
+                ),
+            ],
+            [
+                migrations.AlterField(
+                    "Book",
+                    "title",
+                    models.CharField(
+                        max_length=128,
+                        null=True,
+                        help_text="help",
+                        default=None,
+                    ),
+                ),
+            ],
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/operations/fields\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16595
cat coverage.cover
git checkout f9fe062de5fc0896d6bbbf3f260b5c44473b3c77
git apply /root/pre_state.patch
