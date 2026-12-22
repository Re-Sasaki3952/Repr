#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 78ad4b4b0201003792bfdbf1a7781cbc9ee03539 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 78ad4b4b0201003792bfdbf1a7781cbc9ee03539
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/query.py b/django/db/models/sql/query.py
--- a/django/db/models/sql/query.py
+++ b/django/db/models/sql/query.py
@@ -1124,7 +1124,10 @@ def check_related_objects(self, field, value, opts):
 
     def check_filterable(self, expression):
         """Raise an error if expression cannot be used in a WHERE clause."""
-        if not getattr(expression, 'filterable', True):
+        if (
+            hasattr(expression, 'resolve_expression') and
+            not getattr(expression, 'filterable', True)
+        ):
             raise NotSupportedError(
                 expression.__class__.__name__ + ' is disallowed in the filter '
                 'clause.'

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13028.py b/tests/test_repro_agent_django__django-13028.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13028.py
@@ -0,0 +1,40 @@
+from django.db import connection, models
+from django.test import TransactionTestCase
+
+
+class FilterableRhsLookupTests(TransactionTestCase):
+    available_apps = []
+
+    def test_foreign_key_exact_lookup_accepts_model_instance_with_filterable_field(self):
+        class ProductMetaDataType(models.Model):
+            label = models.CharField(max_length=255, unique=True)
+            filterable = models.BooleanField(default=False)
+
+            class Meta:
+                app_label = "test_repro_agent_django_13028"
+
+        class ProductMetaData(models.Model):
+            value = models.TextField()
+            metadata_type = models.ForeignKey(ProductMetaDataType, on_delete=models.CASCADE)
+
+            class Meta:
+                app_label = "test_repro_agent_django_13028"
+
+        try:
+            with connection.schema_editor() as editor:
+                editor.create_model(ProductMetaDataType)
+                editor.create_model(ProductMetaData)
+
+            metadata_type = ProductMetaDataType.objects.create(label="brand")
+            product_metadata = ProductMetaData.objects.create(
+                value="Dark Vador",
+                metadata_type=metadata_type,
+            )
+
+            qs = ProductMetaData.objects.filter(metadata_type=metadata_type)
+
+            self.assertSequenceEqual(qs, [product_metadata])
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(ProductMetaData)
+                editor.delete_model(ProductMetaDataType)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/query\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13028
cat coverage.cover
git checkout 78ad4b4b0201003792bfdbf1a7781cbc9ee03539
git apply /root/pre_state.patch
