#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD fce90950bef348803fa7cc3e6bc65f4bce429b82 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff fce90950bef348803fa7cc3e6bc65f4bce429b82
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/template/defaultfilters.py b/django/template/defaultfilters.py
--- a/django/template/defaultfilters.py
+++ b/django/template/defaultfilters.py
@@ -586,8 +586,9 @@ def join(value, arg, autoescape=True):
     """Join a list with a string, like Python's ``str.join(list)``."""
     try:
         if autoescape:
-            value = [conditional_escape(v) for v in value]
-        data = conditional_escape(arg).join(value)
+            data = conditional_escape(arg).join([conditional_escape(v) for v in value])
+        else:
+            data = arg.join(value)
     except TypeError:  # Fail silently if arg isn't iterable.
         return value
     return mark_safe(data)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16873.py b/tests/test_repro_agent_django__django-16873.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16873.py
@@ -0,0 +1,19 @@
+from template_tests.utils import setup
+
+from django.test import SimpleTestCase
+
+
+class RegressionTests(SimpleTestCase):
+    @setup({"join_regression": '{% autoescape off %}{{ some_list|join:some_var }}{% endautoescape %}'})
+    def test_join_does_not_escape_separator_when_autoescape_off(self):
+        some_list = [
+            "<p>Hello World!</p>",
+            "beta & me",
+            "<script>Hi!</script>",
+        ]
+        some_var = "<br/>"
+        output = self.engine.render_to_string(
+            "join_regression",
+            {"some_list": some_list, "some_var": some_var},
+        )
+        self.assertEqual(output, some_var.join(some_list))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/template/defaultfilters\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16873
cat coverage.cover
git checkout fce90950bef348803fa7cc3e6bc65f4bce429b82
git apply /root/pre_state.patch
