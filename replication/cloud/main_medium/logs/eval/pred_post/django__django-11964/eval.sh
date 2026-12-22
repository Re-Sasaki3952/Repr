#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD fc2b1cc926e34041953738e58fa6ad3053059b22 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff fc2b1cc926e34041953738e58fa6ad3053059b22
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/enums.py b/django/db/models/enums.py
--- a/django/db/models/enums.py
+++ b/django/db/models/enums.py
@@ -60,7 +60,13 @@ def values(cls):
 
 class Choices(enum.Enum, metaclass=ChoicesMeta):
     """Class for creating enumerated choices."""
-    pass
+
+    def __str__(self):
+        """
+        Use value when cast to str, so that Choices set as model instance
+        attributes are rendered as expected in templates and similar contexts.
+        """
+        return str(self.value)
 
 
 class IntegerChoices(int, Choices):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11964.py b/tests/test_repro_agent_django__django-11964.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11964.py
@@ -0,0 +1,34 @@
+from django.db import connection, models
+from django.test import TransactionTestCase
+from django.test.utils import isolate_apps
+
+
+class EnumChoiceFieldTests(TransactionTestCase):
+    available_apps = []
+
+    @isolate_apps()
+    def test_choice_enum_assignment_returns_primitive_type(self):
+        class MyChoice(models.TextChoices):
+            FIRST_CHOICE = "first", "First choice"
+
+        class MyObject(models.Model):
+            my_str_value = models.CharField(max_length=10, choices=MyChoice.choices)
+
+            class Meta:
+                app_label = "repro_agent_django_11964"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(MyObject)
+
+        try:
+            my_object = MyObject.objects.create(my_str_value=MyChoice.FIRST_CHOICE)
+
+            self.assertIs(type(my_object.my_str_value), str)
+            self.assertEqual(str(my_object.my_str_value), "first")
+
+            my_object.refresh_from_db()
+            self.assertIs(type(my_object.my_str_value), str)
+            self.assertEqual(str(my_object.my_str_value), "first")
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(MyObject)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/enums\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11964
cat coverage.cover
git checkout fc2b1cc926e34041953738e58fa6ad3053059b22
git apply /root/pre_state.patch
