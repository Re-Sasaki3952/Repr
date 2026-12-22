#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 93e892bb645b16ebaf287beb5fe7f3ffe8d10408 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 93e892bb645b16ebaf287beb5fe7f3ffe8d10408
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11019.py b/tests/test_repro_agent_django__django-11019.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11019.py
@@ -0,0 +1,37 @@
+import warnings
+
+from django import forms
+from django.test import SimpleTestCase
+
+
+class ColorPicker(forms.Widget):
+    class Media:
+        js = ['color-picker.js']
+
+
+class SimpleTextWidget(forms.Widget):
+    class Media:
+        js = ['text-editor.js']
+
+
+class FancyTextWidget(forms.Widget):
+    class Media:
+        js = ['text-editor.js', 'text-editor-extras.js', 'color-picker.js']
+
+
+class MediaOrderConflictRegressionTests(SimpleTestCase):
+    def test_form_media_merges_three_widgets_without_spurious_warning(self):
+        class MyForm(forms.Form):
+            background_color = forms.CharField(widget=ColorPicker())
+            intro = forms.CharField(widget=SimpleTextWidget())
+            body = forms.CharField(widget=FancyTextWidget())
+
+        with warnings.catch_warnings(record=True) as caught:
+            warnings.simplefilter("always")
+            media_js = MyForm().media._js
+
+        self.assertEqual(
+            media_js,
+            ['text-editor.js', 'text-editor-extras.js', 'color-picker.js'],
+        )
+        self.assertEqual(caught, [])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/widgets\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11019
cat coverage.cover
git checkout 93e892bb645b16ebaf287beb5fe7f3ffe8d10408
git apply /root/pre_state.patch
