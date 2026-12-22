#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD fa4e963ee7e6876581b5432363603571839ba00c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff fa4e963ee7e6876581b5432363603571839ba00c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/auth/forms.py b/django/contrib/auth/forms.py
--- a/django/contrib/auth/forms.py
+++ b/django/contrib/auth/forms.py
@@ -50,6 +50,9 @@ def get_context(self, name, value, attrs):
         context['summary'] = summary
         return context
 
+    def id_for_label(self, id_):
+        return None
+
 
 class ReadOnlyPasswordHashField(forms.Field):
     widget = ReadOnlyPasswordHashWidget

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14411.py b/tests/test_repro_agent_django__django-14411.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14411.py
@@ -0,0 +1,15 @@
+import django.forms as forms
+from django.contrib.auth.forms import ReadOnlyPasswordHashField
+from django.test import SimpleTestCase
+
+
+class ReadOnlyPasswordHashWidgetLabelTests(SimpleTestCase):
+    def test_label_tag_has_no_for_attribute(self):
+        class TestForm(forms.Form):
+            password = ReadOnlyPasswordHashField(label="Password")
+
+        form = TestForm()
+        self.assertEqual(
+            form["password"].label_tag(label_suffix=""),
+            "<label>Password</label>",
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/auth/forms\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14411
cat coverage.cover
git checkout fa4e963ee7e6876581b5432363603571839ba00c
git apply /root/pre_state.patch
