#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD c86201b6ed4f8256b0a0520c08aa674f623d4127 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff c86201b6ed4f8256b0a0520c08aa674f623d4127
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12747.py b/tests/test_repro_agent_django__django-12747.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12747.py
@@ -0,0 +1,38 @@
+from django.db import connection, models
+from django.test import TransactionTestCase
+from django.test.utils import isolate_apps
+
+
+@isolate_apps("tests")
+class QuerySetDeleteRegressionTests(TransactionTestCase):
+    available_apps = []
+
+    def test_fast_delete_empty_queryset_returns_empty_dict(self):
+        """
+        Regression test for QuerySet.delete() on an empty queryset that
+        qualifies for fast delete.
+
+        The buggy behavior preserves a zero-valued per-model entry:
+            (0, {'tests.EmptyModel': 0})
+
+        The corrected behavior should normalize zero-deletes to:
+            (0, {})
+        """
+        class EmptyModel(models.Model):
+            desc = models.TextField(null=True)
+
+            class Meta:
+                app_label = "tests"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(EmptyModel)
+
+        try:
+            with self.assertNumQueries(1):
+                self.assertEqual(
+                    EmptyModel.objects.filter(desc="missing").delete(),
+                    (0, {}),
+                )
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(EmptyModel)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/deletion\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12747
cat coverage.cover
git checkout c86201b6ed4f8256b0a0520c08aa674f623d4127
git apply /root/pre_state.patch
