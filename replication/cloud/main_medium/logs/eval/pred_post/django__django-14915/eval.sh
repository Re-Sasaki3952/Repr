#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 903aaa35e5ceaa33bfc9b19b7f6da65ce5a91dd4 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 903aaa35e5ceaa33bfc9b19b7f6da65ce5a91dd4
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/forms/models.py b/django/forms/models.py
--- a/django/forms/models.py
+++ b/django/forms/models.py
@@ -1166,6 +1166,9 @@ def __init__(self, value, instance):
     def __str__(self):
         return str(self.value)
 
+    def __hash__(self):
+        return hash(self.value)
+
     def __eq__(self, other):
         if isinstance(other, ModelChoiceIteratorValue):
             other = other.value

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14915.py b/tests/test_repro_agent_django__django-14915.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14915.py
@@ -0,0 +1,41 @@
+import json
+
+from django import forms
+from django.contrib.auth.models import Group
+from django.test import TestCase
+
+
+class ModelChoiceIteratorValueHashabilityTests(TestCase):
+    def test_modelchoiceiteratorvalue_can_be_used_in_dict_membership_during_option_rendering(self):
+        group = Group.objects.create(name='Editors')
+
+        class ShowFieldsSelect(forms.Select):
+            def __init__(self, show_fields, *args, **kwargs):
+                self.show_fields = show_fields
+                super().__init__(*args, **kwargs)
+
+            def create_option(self, name, value, label, selected, index, subindex=None, attrs=None):
+                option = super().create_option(name, value, label, selected, index, subindex, attrs)
+                if not value:
+                    return option
+                if value in self.show_fields:
+                    option['attrs']['data-fields'] = json.dumps(self.show_fields[value])
+                return option
+
+        field = forms.ModelChoiceField(
+            queryset=Group.objects.filter(pk=group.pk),
+            widget=ShowFieldsSelect({group.pk: ['first_name', 'last_name']}),
+            empty_label=None,
+        )
+
+        rendered = field.widget.render('group', None)
+
+        self.assertHTMLEqual(
+            rendered,
+            (
+                '<select name="group">'
+                '<option value="%d" data-fields="[&quot;first_name&quot;, &quot;last_name&quot;]">'
+                'Editors</option>'
+                '</select>'
+            ) % group.pk,
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/models\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14915
cat coverage.cover
git checkout 903aaa35e5ceaa33bfc9b19b7f6da65ce5a91dd4
git apply /root/pre_state.patch
