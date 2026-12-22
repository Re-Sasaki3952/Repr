#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f39634ff229887bf7790c069d0c411b38494ca38 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f39634ff229887bf7790c069d0c411b38494ca38
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/base.py b/django/db/models/base.py
--- a/django/db/models/base.py
+++ b/django/db/models/base.py
@@ -933,7 +933,7 @@ def _prepare_related_fields_for_save(self, operation_name):
                         "%s() prohibited to prevent data loss due to unsaved "
                         "related object '%s'." % (operation_name, field.name)
                     )
-                elif getattr(self, field.attname) is None:
+                elif getattr(self, field.attname) in field.empty_values:
                     # Use pk from related object if it has been saved after
                     # an assignment.
                     setattr(self, field.attname, obj.pk)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13964.py b/tests/test_repro_agent_django__django-13964.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13964.py
@@ -0,0 +1,42 @@
+from django.db import connection, models, transaction
+from django.test import TransactionTestCase, skipUnlessDBFeature
+from django.test.utils import isolate_apps
+
+
+@isolate_apps()
+class ForeignKeyLatePrimaryKeyTests(TransactionTestCase):
+    available_apps = []
+
+    @skipUnlessDBFeature("supports_foreign_keys")
+    def test_parent_fk_is_backfilled_when_related_pk_is_set_later(self):
+        class Product(models.Model):
+            sku = models.CharField(primary_key=True, max_length=50)
+
+            class Meta:
+                app_label = "repro_django_13964"
+
+        class Order(models.Model):
+            product = models.ForeignKey(Product, on_delete=models.CASCADE)
+
+            class Meta:
+                app_label = "repro_django_13964"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(Product)
+            editor.create_model(Order)
+
+        try:
+            with transaction.atomic():
+                order = Order()
+                order.product = Product()
+                order.product.sku = "foo"
+                order.product.save()
+                order.save()
+
+                self.assertEqual(order.product_id, "foo")
+                self.assertTrue(Order.objects.filter(product=order.product).exists())
+                self.assertEqual(Order.objects.get(pk=order.pk).product_id, "foo")
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(Order)
+                editor.delete_model(Product)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/base\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13964
cat coverage.cover
git checkout f39634ff229887bf7790c069d0c411b38494ca38
git apply /root/pre_state.patch
