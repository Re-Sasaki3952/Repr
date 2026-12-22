#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 5eb6a2b33d70b9889e1cafa12594ad6f80773d3a >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 5eb6a2b33d70b9889e1cafa12594ad6f80773d3a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/query.py b/django/db/models/sql/query.py
--- a/django/db/models/sql/query.py
+++ b/django/db/models/sql/query.py
@@ -748,6 +748,7 @@ def deferred_to_data(self, target):
                     cur_model = source.related_model
                 else:
                     cur_model = source.remote_field.model
+                cur_model = cur_model._meta.concrete_model
                 opts = cur_model._meta
                 # Even if we're "just passing through" this model, we must add
                 # both the current model's pk and the related reference field

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15814.py b/tests/test_repro_agent_django__django-15814.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15814.py
@@ -0,0 +1,58 @@
+"""
+Regression test for QuerySet.only() after select_related() on proxy models.
+
+This test exercises the proxy-model path described in the issue:
+select_related("custom").only("custom__name") should materialize the related
+proxy instance without crashing and should preserve the concrete PK.
+"""
+
+from django.db import connection, models
+from django.test import TransactionTestCase
+
+
+class SelectRelatedOnlyProxyModelTests(TransactionTestCase):
+    available_apps = ["django.contrib.contenttypes"]
+
+    def test_only_after_select_related_on_proxy_model(self):
+        class CustomModel(models.Model):
+            name = models.CharField(max_length=16)
+
+            class Meta:
+                app_label = "contenttypes"
+
+        class ProxyCustomModel(CustomModel):
+            class Meta:
+                app_label = "contenttypes"
+                proxy = True
+
+        class AnotherModel(models.Model):
+            custom = models.ForeignKey(
+                ProxyCustomModel,
+                on_delete=models.SET_NULL,
+                null=True,
+                blank=True,
+            )
+
+            class Meta:
+                app_label = "contenttypes"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(CustomModel)
+            editor.create_model(AnotherModel)
+
+        try:
+            custom = ProxyCustomModel.objects.create(name="custom")
+            AnotherModel.objects.create(custom=custom)
+
+            objs = list(
+                AnotherModel.objects.select_related("custom").only("custom__name")
+            )
+
+            self.assertEqual(len(objs), 1)
+            self.assertIsInstance(objs[0].custom, ProxyCustomModel)
+            self.assertEqual(objs[0].custom.pk, custom.pk)
+            self.assertEqual(objs[0].custom.name, "custom")
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(AnotherModel)
+                editor.delete_model(CustomModel)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/query\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15814
cat coverage.cover
git checkout 5eb6a2b33d70b9889e1cafa12594ad6f80773d3a
git apply /root/pre_state.patch
