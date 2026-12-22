#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 2c01ebb4be5d53cbf6450f356c10e436025d6d07 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 2c01ebb4be5d53cbf6450f356c10e436025d6d07
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/forms/widgets.py b/django/forms/widgets.py
--- a/django/forms/widgets.py
+++ b/django/forms/widgets.py
@@ -849,9 +849,7 @@ def get_context(self, name, value, attrs):
         return context
 
     def id_for_label(self, id_):
-        if id_:
-            id_ += '_0'
-        return id_
+        return ''
 
     def value_from_datadict(self, data, files, name):
         return [

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15061.py b/tests/test_repro_agent_django__django-15061.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15061.py
@@ -0,0 +1,76 @@
+from datetime import datetime
+
+from django.forms import (
+    CharField,
+    Form,
+    MultiValueField,
+    MultiWidget,
+    MultipleChoiceField,
+    SelectMultiple,
+    SplitDateTimeField,
+    SplitDateTimeWidget,
+    TextInput,
+)
+from django.test import SimpleTestCase
+
+
+beatles = (('J', 'John'), ('P', 'Paul'), ('G', 'George'), ('R', 'Ringo'))
+
+
+class ComplexMultiWidget(MultiWidget):
+    def __init__(self, attrs=None):
+        widgets = (
+            TextInput(),
+            SelectMultiple(choices=beatles),
+            SplitDateTimeWidget(),
+        )
+        super().__init__(widgets, attrs)
+
+    def decompress(self, value):
+        if value:
+            data = value.split(',')
+            return [
+                data[0],
+                list(data[1]),
+                datetime.strptime(data[2], "%Y-%m-%d %H:%M:%S"),
+            ]
+        return [None, None, None]
+
+
+class ComplexField(MultiValueField):
+    def __init__(self, **kwargs):
+        fields = (
+            CharField(),
+            MultipleChoiceField(choices=beatles),
+            SplitDateTimeField(),
+        )
+        super().__init__(fields, **kwargs)
+
+    def compress(self, data_list):
+        if data_list:
+            return '%s,%s,%s' % (data_list[0], ''.join(data_list[1]), data_list[2])
+        return None
+
+
+class ComplexFieldForm(Form):
+    field1 = ComplexField(widget=ComplexMultiWidget())
+
+
+class MultiWidgetLabelTest(SimpleTestCase):
+    def test_form_as_table_does_not_render_for_on_multwidget_label(self):
+        form = ComplexFieldForm()
+        self.assertHTMLEqual(
+            form.as_table(),
+            """
+            <tr><th><label>Field1:</label></th>
+            <td><input type="text" name="field1_0" id="id_field1_0" required>
+            <select multiple name="field1_1" id="id_field1_1" required>
+            <option value="J">John</option>
+            <option value="P">Paul</option>
+            <option value="G">George</option>
+            <option value="R">Ringo</option>
+            </select>
+            <input type="text" name="field1_2_0" id="id_field1_2_0" required>
+            <input type="text" name="field1_2_1" id="id_field1_2_1" required></td></tr>
+            """,
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/widgets\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15061
cat coverage.cover
git checkout 2c01ebb4be5d53cbf6450f356c10e436025d6d07
git apply /root/pre_state.patch
