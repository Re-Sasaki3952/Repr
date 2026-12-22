#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 42e8cf47c7ee2db238bf91197ea398126c546741 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 42e8cf47c7ee2db238bf91197ea398126c546741
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/forms/models.py b/django/forms/models.py
--- a/django/forms/models.py
+++ b/django/forms/models.py
@@ -1284,7 +1284,11 @@ def to_python(self, value):
                 value = getattr(value, key)
             value = self.queryset.get(**{key: value})
         except (ValueError, TypeError, self.queryset.model.DoesNotExist):
-            raise ValidationError(self.error_messages['invalid_choice'], code='invalid_choice')
+            raise ValidationError(
+                self.error_messages['invalid_choice'],
+                code='invalid_choice',
+                params={'value': value},
+            )
         return value
 
     def validate(self, value):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13933.py b/tests/test_repro_agent_django__django-13933.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13933.py
@@ -0,0 +1,22 @@
+from django.contrib.contenttypes.models import ContentType
+from django.core.exceptions import ValidationError
+from django.forms import ModelChoiceField
+from django.test import TestCase
+
+
+class ModelChoiceFieldInvalidChoiceMessageTests(TestCase):
+    def test_invalid_choice_message_includes_value(self):
+        # Create a few valid choices for the field's queryset.
+        ContentType.objects.create(app_label='repro_app', model='alpha')
+        ContentType.objects.create(app_label='repro_app', model='beta')
+        ContentType.objects.create(app_label='repro_app', model='gamma')
+
+        field = ModelChoiceField(
+            queryset=ContentType.objects.filter(app_label='repro_app'),
+        )
+
+        with self.assertRaisesMessage(
+            ValidationError,
+            "['Select a valid choice. 999 is not one of the available choices.']",
+        ):
+            field.clean('999')

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/models\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13933
cat coverage.cover
git checkout 42e8cf47c7ee2db238bf91197ea398126c546741
git apply /root/pre_state.patch
