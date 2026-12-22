#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD bceadd2788dc2dad53eba0caae172bd8522fd483 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff bceadd2788dc2dad53eba0caae172bd8522fd483
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/fields/__init__.py b/django/db/models/fields/__init__.py
--- a/django/db/models/fields/__init__.py
+++ b/django/db/models/fields/__init__.py
@@ -1709,7 +1709,7 @@ def get_prep_value(self, value):
 
     def formfield(self, **kwargs):
         return super().formfield(**{
-            'path': self.path,
+            'path': self.path() if callable(self.path) else self.path,
             'match': self.match,
             'recursive': self.recursive,
             'form_class': forms.FilePathField,

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-10924.py b/tests/test_repro_agent_django__django-10924.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-10924.py
@@ -0,0 +1,23 @@
+import tempfile
+
+from django.db import models
+from django.test import SimpleTestCase
+
+
+class FilePathFieldCallablePathTests(SimpleTestCase):
+    def test_callable_path_is_preserved_in_deconstruct_and_resolved_for_formfield(self):
+        with tempfile.TemporaryDirectory() as temp_dir:
+            def path_callable():
+                return temp_dir
+
+            field = models.FilePathField(path=path_callable)
+
+            name, path, args, kwargs = field.deconstruct()
+            self.assertIsNone(name)
+            self.assertEqual(path, "django.db.models.FilePathField")
+            self.assertEqual(args, [])
+            self.assertEqual(kwargs, {"path": path_callable})
+            self.assertIs(kwargs["path"], path_callable)
+
+            formfield = field.formfield()
+            self.assertEqual(formfield.path, temp_dir)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/fields/__init__\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-10924
cat coverage.cover
git checkout bceadd2788dc2dad53eba0caae172bd8522fd483
git apply /root/pre_state.patch
