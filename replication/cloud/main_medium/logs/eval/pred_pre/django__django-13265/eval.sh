#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b2b0711b555fa292751763c2df4fe577c396f265 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b2b0711b555fa292751763c2df4fe577c396f265
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13265.py b/tests/test_repro_agent_django__django-13265.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13265.py
@@ -0,0 +1,61 @@
+from django.db import models
+from django.db.migrations.autodetector import MigrationAutodetector
+from django.db.migrations.state import ModelState
+from django.test import SimpleTestCase
+
+
+class OrderWithRespectToIndexRegressionTests(SimpleTestCase):
+    def make_project_state(self, model_states):
+        project_state = __import__("django.db.migrations.state", fromlist=["ProjectState"]).ProjectState()
+        for model_state in model_states:
+            project_state.add_model(model_state.clone())
+        return project_state
+
+    def get_changes(self, before_states, after_states):
+        return MigrationAutodetector(
+            self.make_project_state(before_states),
+            self.make_project_state(after_states),
+        )._detect_changes()
+
+    def test_alter_order_with_respect_to_runs_before_index_on__order(self):
+        """
+        Regression test for a crash when an index references the synthetic
+        "_order" field created by order_with_respect_to.
+
+        The migration autodetector must schedule AlterOrderWithRespectTo before
+        AddIndex, so the index is created only after _order exists.
+        """
+        look = ModelState(
+            "repro",
+            "Look",
+            [
+                ("id", models.AutoField(primary_key=True)),
+            ],
+        )
+        look_image = ModelState(
+            "repro",
+            "LookImage",
+            [
+                ("id", models.AutoField(primary_key=True)),
+                ("look", models.ForeignKey("repro.Look", models.CASCADE)),
+            ],
+            options={
+                "order_with_respect_to": "look",
+                "indexes": [
+                    models.Index(fields=["look", "_order"], name="lookimg_look_order_idx"),
+                ],
+            },
+        )
+
+        changes = self.get_changes([look], [look, look_image])
+
+        self.assertEqual(set(changes), {"repro"})
+        self.assertEqual(len(changes["repro"]), 1)
+
+        migration = changes["repro"][0]
+        self.assertEqual(
+            [operation.__class__.__name__ for operation in migration.operations],
+            ["CreateModel", "AlterOrderWithRespectTo", "AddIndex"],
+        )
+        self.assertEqual(migration.operations[1].order_with_respect_to, "look")
+        self.assertEqual(migration.operations[2].index.fields, ["look", "_order"])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/autodetector\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13265
cat coverage.cover
git checkout b2b0711b555fa292751763c2df4fe577c396f265
git apply /root/pre_state.patch
