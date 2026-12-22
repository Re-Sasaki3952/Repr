#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 04b15022e8d1f49af69d8a1e6cd678f31f1280ff >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 04b15022e8d1f49af69d8a1e6cd678f31f1280ff
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/forms/boundfield.py b/django/forms/boundfield.py
--- a/django/forms/boundfield.py
+++ b/django/forms/boundfield.py
@@ -96,9 +96,17 @@ def as_widget(self, widget=None, attrs=None, only_initial=False):
             attrs.setdefault(
                 "id", self.html_initial_id if only_initial else self.auto_id
             )
+        if only_initial and self.html_initial_name in self.form.data:
+            # Propagate the hidden initial value.
+            value = self.form._widget_data_value(
+                self.field.hidden_widget(),
+                self.html_initial_name,
+            )
+        else:
+            value = self.value()
         return widget.render(
             name=self.html_initial_name if only_initial else self.html_name,
-            value=self.value(),
+            value=value,
             attrs=attrs,
             renderer=self.form.renderer,
         )

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16229.py b/tests/test_repro_agent_django__django-16229.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16229.py
@@ -0,0 +1,68 @@
+import re
+from html import unescape
+
+from django import forms
+from django.core.exceptions import ValidationError
+from django.db import models
+from django.forms.models import inlineformset_factory
+from django.test import SimpleTestCase
+
+
+class CallableDefaultInlineFormsetTests(SimpleTestCase):
+    def test_inline_callable_default_second_submit_still_shows_error(self):
+        class Thing(models.Model):
+            class Meta:
+                app_label = "repro"
+
+        class RelatedModel(models.Model):
+            thing = models.ForeignKey(Thing, on_delete=models.CASCADE)
+            # Backend-agnostic field; the bug is in callable-default propagation
+            # and hidden-initial change detection.
+            plop = models.JSONField(default=list)
+
+            class Meta:
+                app_label = "repro"
+
+        class RelatedModelForm(forms.ModelForm):
+            def clean(self):
+                raise ValidationError("whatever")
+
+            class Meta:
+                model = RelatedModel
+                fields = "__all__"
+
+        FormSet = inlineformset_factory(
+            Thing,
+            RelatedModel,
+            form=RelatedModelForm,
+            fields="__all__",
+            extra=1,
+            can_delete=False,
+        )
+
+        instance = Thing()
+        prefix = FormSet.get_default_prefix()
+
+        first_post = {
+            f"{prefix}-TOTAL_FORMS": "1",
+            f"{prefix}-INITIAL_FORMS": "0",
+            f"{prefix}-MIN_NUM_FORMS": "0",
+            f"{prefix}-MAX_NUM_FORMS": "1000",
+            f"{prefix}-0-plop": '["test"]',
+        }
+
+        first_formset = FormSet(data=first_post, instance=instance)
+        self.assertFalse(first_formset.is_valid())
+        self.assertIn("whatever", first_formset.forms[0].errors.as_text())
+
+        hidden_name = first_formset.forms[0]["plop"].html_initial_name
+        hidden_html = first_formset.forms[0]["plop"].as_hidden(only_initial=True)
+        match = re.search(r'value="([^"]*)"', hidden_html)
+        self.assertIsNotNone(match)
+
+        second_post = first_post.copy()
+        second_post[hidden_name] = unescape(match.group(1))
+
+        second_formset = FormSet(data=second_post, instance=instance)
+        self.assertFalse(second_formset.is_valid())
+        self.assertIn("whatever", second_formset.forms[0].errors.as_text())

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/boundfield\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16229
cat coverage.cover
git checkout 04b15022e8d1f49af69d8a1e6cd678f31f1280ff
git apply /root/pre_state.patch
