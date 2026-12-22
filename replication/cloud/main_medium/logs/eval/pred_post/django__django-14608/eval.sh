#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7f33c1e22dbc34a7afae7967783725b10f1f13b1 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7f33c1e22dbc34a7afae7967783725b10f1f13b1
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/forms/formsets.py b/django/forms/formsets.py
--- a/django/forms/formsets.py
+++ b/django/forms/formsets.py
@@ -333,7 +333,7 @@ def full_clean(self):
         self._non_form_errors.
         """
         self._errors = []
-        self._non_form_errors = self.error_class()
+        self._non_form_errors = self.error_class(error_class='nonform')
         empty_forms_count = 0
 
         if not self.is_bound:  # Stop further processing.
@@ -380,7 +380,10 @@ def full_clean(self):
             # Give self.clean() a chance to do cross-form validation.
             self.clean()
         except ValidationError as e:
-            self._non_form_errors = self.error_class(e.error_list)
+            self._non_form_errors = self.error_class(
+                e.error_list,
+                error_class='nonform'
+            )
 
     def clean(self):
         """

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14608.py b/tests/test_repro_agent_django__django-14608.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14608.py
@@ -0,0 +1,30 @@
+from django.core.exceptions import ValidationError
+from django.forms import BaseFormSet, CharField, Form, formset_factory
+from django.test import SimpleTestCase
+
+
+class NameForm(Form):
+    name = CharField()
+
+
+class FormSetNonFormErrorsTests(SimpleTestCase):
+    def test_non_form_errors_use_nonform_css_class(self):
+        class ErroringFormSet(BaseFormSet):
+            def clean(self):
+                super().clean()
+                raise ValidationError("Non-form error")
+
+        ErroringFormSetClass = formset_factory(NameForm, formset=ErroringFormSet, extra=0)
+        formset = ErroringFormSetClass(
+            data={
+                "form-TOTAL_FORMS": "1",
+                "form-INITIAL_FORMS": "0",
+                "form-0-name": "Alice",
+            },
+        )
+
+        self.assertFalse(formset.is_valid())
+        self.assertHTMLEqual(
+            str(formset.non_form_errors()),
+            '<ul class="errorlist nonform"><li>Non-form error</li></ul>',
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/formsets\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14608
cat coverage.cover
git checkout 7f33c1e22dbc34a7afae7967783725b10f1f13b1
git apply /root/pre_state.patch
