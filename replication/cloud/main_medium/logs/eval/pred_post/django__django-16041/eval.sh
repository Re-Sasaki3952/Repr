#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 6df9398cce063874ae4d59db126d4adacb0fa8d3 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 6df9398cce063874ae4d59db126d4adacb0fa8d3
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/forms/formsets.py b/django/forms/formsets.py
--- a/django/forms/formsets.py
+++ b/django/forms/formsets.py
@@ -257,14 +257,15 @@ def extra_forms(self):
 
     @property
     def empty_form(self):
-        form = self.form(
-            auto_id=self.auto_id,
-            prefix=self.add_prefix("__prefix__"),
-            empty_permitted=True,
-            use_required_attribute=False,
+        form_kwargs = {
             **self.get_form_kwargs(None),
-            renderer=self.renderer,
-        )
+            "auto_id": self.auto_id,
+            "prefix": self.add_prefix("__prefix__"),
+            "empty_permitted": True,
+            "use_required_attribute": False,
+            "renderer": self.renderer,
+        }
+        form = self.form(**form_kwargs)
         self.add_fields(form, None)
         return form
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16041.py b/tests/test_repro_agent_django__django-16041.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16041.py
@@ -0,0 +1,19 @@
+from django.forms import CharField, Form
+from django.forms.formsets import formset_factory
+from django.test import SimpleTestCase
+
+
+class EmptyFormKwargForm(Form):
+    name = CharField()
+
+
+class EmptyFormKwargFormSetTests(SimpleTestCase):
+    def test_empty_form_ignores_empty_permitted_in_form_kwargs(self):
+        FormSet = formset_factory(EmptyFormKwargForm)
+
+        formset = FormSet(form_kwargs={"empty_permitted": True})
+
+        # Accessing empty_form should not crash, and the empty form should still
+        # be constructed with empty_permitted=True.
+        empty_form = formset.empty_form
+        self.assertTrue(empty_form.empty_permitted)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/formsets\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16041
cat coverage.cover
git checkout 6df9398cce063874ae4d59db126d4adacb0fa8d3
git apply /root/pre_state.patch
