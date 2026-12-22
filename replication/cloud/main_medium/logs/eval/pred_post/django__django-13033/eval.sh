#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a59de6e89e8dc1f3e71c9a5a5bbceb373ea5247e >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a59de6e89e8dc1f3e71c9a5a5bbceb373ea5247e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/compiler.py b/django/db/models/sql/compiler.py
--- a/django/db/models/sql/compiler.py
+++ b/django/db/models/sql/compiler.py
@@ -727,7 +727,12 @@ def find_ordering_name(self, name, opts, alias=None, default_order='ASC',
         # If we get to this point and the field is a relation to another model,
         # append the default ordering for that model unless it is the pk
         # shortcut or the attribute name of the field that is specified.
-        if field.is_relation and opts.ordering and getattr(field, 'attname', None) != name and name != 'pk':
+        if (
+            field.is_relation and
+            opts.ordering and
+            getattr(field, 'attname', None) != pieces[-1] and
+            name != 'pk'
+        ):
             # Firstly, avoid infinite loops.
             already_seen = already_seen or set()
             join_tuple = tuple(getattr(self.query.alias_map[j], 'join_cols', None) for j in joins)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13033.py b/tests/test_repro_agent_django__django-13033.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13033.py
@@ -0,0 +1,64 @@
+from django.db import connection, models
+from django.test import TransactionTestCase
+from django.test.utils import isolate_apps
+
+
+class OrderingRegressionTests(TransactionTestCase):
+    available_apps = []
+
+    @isolate_apps()
+    def test_order_by_self_referential_fk_attname_uses_direct_column(self):
+        class OneModel(models.Model):
+            id = models.BigAutoField(primary_key=True)
+            root = models.ForeignKey("self", on_delete=models.CASCADE, null=True)
+            oneval = models.BigIntegerField(null=True)
+
+            class Meta:
+                app_label = "repro_django_13033"
+                ordering = ("-id",)
+
+        class TwoModel(models.Model):
+            id = models.BigAutoField(primary_key=True)
+            record = models.ForeignKey(OneModel, on_delete=models.CASCADE)
+            twoval = models.BigIntegerField(null=True)
+
+            class Meta:
+                app_label = "repro_django_13033"
+
+        with connection.schema_editor(atomic=False) as editor:
+            editor.create_model(OneModel)
+            editor.create_model(TwoModel)
+
+        try:
+            root1 = OneModel.objects.create(oneval=10)
+            root2 = OneModel.objects.create(oneval=20)
+            root3 = OneModel.objects.create(oneval=30)
+
+            child1 = OneModel.objects.create(root=root1, oneval=1)
+            child2 = OneModel.objects.create(root=root2, oneval=2)
+            child3 = OneModel.objects.create(root=root3, oneval=3)
+
+            TwoModel.objects.create(record=child2, twoval=2)
+            TwoModel.objects.create(record=child3, twoval=3)
+            TwoModel.objects.create(record=child1, twoval=1)
+
+            for ordering, expected_twovals, direction in (
+                ("record__root_id", [1, 2, 3], "ASC"),
+                ("-record__root_id", [3, 2, 1], "DESC"),
+            ):
+                with self.subTest(ordering=ordering):
+                    qs = TwoModel.objects.filter(record__oneval__in=[1, 2, 3]).order_by(ordering)
+
+                    self.assertSequenceEqual(list(qs.values_list("twoval", flat=True)), expected_twovals)
+
+                    sql = str(qs.query)
+                    self.assertEqual(sql.count("JOIN"), 1)
+                    self.assertNotIn("LEFT OUTER JOIN", sql)
+                    self.assertIn(
+                        f'ORDER BY "{OneModel._meta.db_table}"."root_id" {direction}',
+                        sql,
+                    )
+        finally:
+            with connection.schema_editor(atomic=False) as editor:
+                editor.delete_model(TwoModel)
+                editor.delete_model(OneModel)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/compiler\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13033
cat coverage.cover
git checkout a59de6e89e8dc1f3e71c9a5a5bbceb373ea5247e
git apply /root/pre_state.patch
