#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 44c24bf02835323d5418512ebe8e76166739ebf8 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 44c24bf02835323d5418512ebe8e76166739ebf8
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15902.py b/tests/test_repro_agent_django__django-15902.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15902.py
@@ -0,0 +1,45 @@
+import warnings
+
+from django.forms import CharField, Form, formset_factory
+from django.forms.renderers import get_default_renderer
+from django.test import SimpleTestCase
+from django.test.utils import isolate_lru_cache
+from django.utils.deprecation import RemovedInDjango50Warning
+
+
+class ChoiceForm(Form):
+    choice = CharField()
+
+
+class ManagementFormDeprecationTests(SimpleTestCase):
+    def test_management_form_does_not_warn(self):
+        """
+        Rendering only a formset's management form should not emit the
+        default-template deprecation warning.
+
+        This exercises the exact code path described in the issue:
+        stringifying formset.management_form while using the legacy
+        DjangoTemplates renderer.
+        """
+        with isolate_lru_cache(get_default_renderer), self.settings(
+            FORM_RENDERER="django.forms.renderers.DjangoTemplates",
+        ):
+            ChoiceFormSet = formset_factory(ChoiceForm)
+            formset = ChoiceFormSet()
+
+            with warnings.catch_warnings(record=True) as recorded:
+                warnings.simplefilter("always")
+                rendered = str(formset.management_form)
+
+            # Make sure we exercised the management form render path.
+            self.assertIn('name="form-TOTAL_FORMS"', rendered)
+            self.assertIn('name="form-INITIAL_FORMS"', rendered)
+            self.assertIn('name="form-MIN_NUM_FORMS"', rendered)
+            self.assertIn('name="form-MAX_NUM_FORMS"', rendered)
+
+            # Correct behavior after the fix: management form rendering should
+            # not emit the deprecation warning for django/forms/default.html.
+            self.assertFalse(
+                any(w.category is RemovedInDjango50Warning for w in recorded),
+                msg=f"Unexpected deprecation warning(s): {recorded}",
+            )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/formsets\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15902
cat coverage.cover
git checkout 44c24bf02835323d5418512ebe8e76166739ebf8
git apply /root/pre_state.patch
