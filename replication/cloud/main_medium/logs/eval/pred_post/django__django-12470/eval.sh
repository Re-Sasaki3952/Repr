#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 142ab6846ac09d6d401e26fc8b6b988a583ac0f5 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 142ab6846ac09d6d401e26fc8b6b988a583ac0f5
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/compiler.py b/django/db/models/sql/compiler.py
--- a/django/db/models/sql/compiler.py
+++ b/django/db/models/sql/compiler.py
@@ -709,9 +709,9 @@ def find_ordering_name(self, name, opts, alias=None, default_order='ASC',
         field, targets, alias, joins, path, opts, transform_function = self._setup_joins(pieces, opts, alias)
 
         # If we get to this point and the field is a relation to another model,
-        # append the default ordering for that model unless the attribute name
-        # of the field is specified.
-        if field.is_relation and opts.ordering and getattr(field, 'attname', None) != name:
+        # append the default ordering for that model unless it is the pk
+        # shortcut or the attribute name of the field that is specified.
+        if field.is_relation and opts.ordering and getattr(field, 'attname', None) != name and name != 'pk':
             # Firstly, avoid infinite loops.
             already_seen = already_seen or set()
             join_tuple = tuple(getattr(self.query.alias_map[j], 'join_cols', None) for j in joins)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12470.py b/tests/test_repro_agent_django__django-12470.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12470.py
@@ -0,0 +1,39 @@
+"""
+Regression test for inherited default ordering from a parent model.
+"""
+
+from django.db import connection, models
+from django.test import TransactionTestCase
+from django.test.utils import isolate_apps
+
+
+class InheritedOrderingRegressionTest(TransactionTestCase):
+    available_apps = []
+
+    @isolate_apps()
+    def test_inherited_parent_ordering_desc_pk(self):
+        class Parent(models.Model):
+            class Meta:
+                app_label = "repro_ordering"
+                ordering = ["-pk"]
+
+        class Child(Parent):
+            class Meta:
+                app_label = "repro_ordering"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(Parent)
+            editor.create_model(Child)
+
+        try:
+            child1 = Child.objects.create()
+            child2 = Child.objects.create()
+
+            self.assertEqual(
+                list(Child.objects.values_list("pk", flat=True)),
+                [child2.pk, child1.pk],
+            )
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(Child)
+                editor.delete_model(Parent)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/compiler\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12470
cat coverage.cover
git checkout 142ab6846ac09d6d401e26fc8b6b988a583ac0f5
git apply /root/pre_state.patch
