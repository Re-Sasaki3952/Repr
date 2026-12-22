#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 755dbf39fcdc491fe9b588358303e259c7750be4 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 755dbf39fcdc491fe9b588358303e259c7750be4
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/query.py b/django/db/models/sql/query.py
--- a/django/db/models/sql/query.py
+++ b/django/db/models/sql/query.py
@@ -1077,10 +1077,14 @@ def resolve_lookup_value(self, value, can_reuse, allow_joins):
         elif isinstance(value, (list, tuple)):
             # The items of the iterable may be expressions and therefore need
             # to be resolved independently.
-            return type(value)(
+            values = (
                 self.resolve_lookup_value(sub_value, can_reuse, allow_joins)
                 for sub_value in value
             )
+            type_ = type(value)
+            if hasattr(type_, '_make'):  # namedtuple
+                return type_(*values)
+            return type_(values)
         return value
 
     def solve_lookup_type(self, lookup):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13590.py b/tests/test_repro_agent_django__django-13590.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13590.py
@@ -0,0 +1,41 @@
+from collections import namedtuple
+
+from django.db import connection, models
+from django.test import TransactionTestCase
+
+
+class RangeLookupNamedTupleTests(TransactionTestCase):
+    available_apps = []
+
+    def test_range_lookup_accepts_namedtuple_rhs(self):
+        class Company(models.Model):
+            name = models.CharField(max_length=100)
+            num_employees = models.IntegerField()
+
+            class Meta:
+                app_label = "repro_agent_django__django_13590"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(Company)
+
+        try:
+            Company.objects.bulk_create(
+                [
+                    Company(name="Too Small Ltd", num_employees=10),
+                    Company(name="Mid One Ltd", num_employees=20),
+                    Company(name="Mid Two Ltd", num_employees=30),
+                    Company(name="Upper Ltd", num_employees=40),
+                    Company(name="Too Large Ltd", num_employees=50),
+                ]
+            )
+
+            Bounds = namedtuple("Bounds", "near far")
+            queryset = Company.objects.filter(num_employees__range=Bounds(20, 40))
+
+            self.assertSequenceEqual(
+                list(queryset.order_by("num_employees").values_list("name", flat=True)),
+                ["Mid One Ltd", "Mid Two Ltd", "Upper Ltd"],
+            )
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(Company)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/query\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13590
cat coverage.cover
git checkout 755dbf39fcdc491fe9b588358303e259c7750be4
git apply /root/pre_state.patch
