#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 910ecd1b8df7678f45c3d507dde6bcb1faafa243 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 910ecd1b8df7678f45c3d507dde6bcb1faafa243
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/forms/boundfield.py b/django/forms/boundfield.py
--- a/django/forms/boundfield.py
+++ b/django/forms/boundfield.py
@@ -277,7 +277,7 @@ def template_name(self):
 
     @property
     def id_for_label(self):
-        return 'id_%s_%s' % (self.data['name'], self.data['index'])
+        return self.data['attrs'].get('id')
 
     @property
     def choice_label(self):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14534.py b/tests/test_repro_agent_django__django-14534.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14534.py
@@ -0,0 +1,18 @@
+from django import forms
+from django.forms import CheckboxSelectMultiple
+from django.test import SimpleTestCase
+
+
+class CheckboxSelectMultipleTest(SimpleTestCase):
+    def test_bound_widget_id_for_label_uses_option_id(self):
+        class TestForm(forms.Form):
+            f = forms.MultipleChoiceField(
+                choices=[('a', 'A')],
+                widget=CheckboxSelectMultiple,
+            )
+
+        bound_field = TestForm(auto_id='custom_%s')['f']
+        subwidget = bound_field.subwidgets[0]
+
+        self.assertEqual(subwidget.data['attrs']['id'], 'custom_f_0')
+        self.assertEqual(subwidget.id_for_label, 'custom_f_0')

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/boundfield\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14534
cat coverage.cover
git checkout 910ecd1b8df7678f45c3d507dde6bcb1faafa243
git apply /root/pre_state.patch
