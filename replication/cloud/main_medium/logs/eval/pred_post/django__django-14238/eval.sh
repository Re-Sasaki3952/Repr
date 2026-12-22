#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 30e123ed351317b7527f632b3b7dc4e81e850449 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 30e123ed351317b7527f632b3b7dc4e81e850449
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/fields/__init__.py b/django/db/models/fields/__init__.py
--- a/django/db/models/fields/__init__.py
+++ b/django/db/models/fields/__init__.py
@@ -2524,7 +2524,7 @@ def __instancecheck__(self, instance):
         return isinstance(instance, self._subclasses) or super().__instancecheck__(instance)
 
     def __subclasscheck__(self, subclass):
-        return subclass in self._subclasses or super().__subclasscheck__(subclass)
+        return issubclass(subclass, self._subclasses) or super().__subclasscheck__(subclass)
 
 
 class AutoField(AutoFieldMixin, IntegerField, metaclass=AutoFieldMeta):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14238.py b/tests/test_repro_agent_django__django-14238.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14238.py
@@ -0,0 +1,25 @@
+import sys
+import types
+
+from django.db import models
+from django.test import SimpleTestCase, override_settings
+from django.test.utils import isolate_apps
+
+
+@isolate_apps("model_options")
+class TestDefaultPK(SimpleTestCase):
+    @override_settings(DEFAULT_AUTO_FIELD="repro_default_auto_field.MyBigAutoField")
+    def test_default_auto_field_accepts_big_auto_field_subclass(self):
+        class MyBigAutoField(models.BigAutoField):
+            pass
+
+        module_name = "repro_default_auto_field"
+        module = types.ModuleType(module_name)
+        module.MyBigAutoField = MyBigAutoField
+        sys.modules[module_name] = module
+
+        class Model(models.Model):
+            class Meta:
+                app_label = "model_options"
+
+        self.assertIsInstance(Model._meta.pk, MyBigAutoField)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/fields/__init__\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14238
cat coverage.cover
git checkout 30e123ed351317b7527f632b3b7dc4e81e850449
git apply /root/pre_state.patch
