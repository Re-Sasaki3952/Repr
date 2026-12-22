#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d51c50d836c5cf8db5566da17963f871be554615 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d51c50d836c5cf8db5566da17963f871be554615
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/views/debug.py b/django/views/debug.py
--- a/django/views/debug.py
+++ b/django/views/debug.py
@@ -90,6 +90,10 @@ def cleanse_setting(self, key, value):
                 cleansed = self.cleansed_substitute
             elif isinstance(value, dict):
                 cleansed = {k: self.cleanse_setting(k, v) for k, v in value.items()}
+            elif isinstance(value, list):
+                cleansed = [self.cleanse_setting('', v) for v in value]
+            elif isinstance(value, tuple):
+                cleansed = tuple([self.cleanse_setting('', v) for v in value])
             else:
                 cleansed = value
         except TypeError:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12700.py b/tests/test_repro_agent_django__django-12700.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12700.py
@@ -0,0 +1,60 @@
+from django.test import SimpleTestCase
+from django.views.debug import SafeExceptionReporterFilter
+
+
+class SafeExceptionReporterFilterTests(SimpleTestCase):
+    def test_get_safe_settings_recurses_into_nested_iterables(self):
+        foobar = {
+            "foo": "value",
+            "secret": "value",
+            "token": "value",
+            "nested": [
+                {
+                    "foo": "value",
+                    "secret": "value",
+                    "token": "value",
+                },
+                [
+                    {
+                        "foo": "value",
+                        "secret": "value",
+                        "token": "value",
+                    },
+                    {
+                        "foo": "value",
+                        "secret": "value",
+                        "token": "value",
+                    },
+                ],
+            ],
+        }
+
+        expected = {
+            "foo": "value",
+            "secret": SafeExceptionReporterFilter.cleansed_substitute,
+            "token": SafeExceptionReporterFilter.cleansed_substitute,
+            "nested": [
+                {
+                    "foo": "value",
+                    "secret": SafeExceptionReporterFilter.cleansed_substitute,
+                    "token": SafeExceptionReporterFilter.cleansed_substitute,
+                },
+                [
+                    {
+                        "foo": "value",
+                        "secret": SafeExceptionReporterFilter.cleansed_substitute,
+                        "token": SafeExceptionReporterFilter.cleansed_substitute,
+                    },
+                    {
+                        "foo": "value",
+                        "secret": SafeExceptionReporterFilter.cleansed_substitute,
+                        "token": SafeExceptionReporterFilter.cleansed_substitute,
+                    },
+                ],
+            ],
+        }
+
+        with self.settings(DEBUG=True, FOOBAR=foobar):
+            safe_settings = SafeExceptionReporterFilter().get_safe_settings()
+
+        self.assertEqual(safe_settings["FOOBAR"], expected)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/views/debug\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12700
cat coverage.cover
git checkout d51c50d836c5cf8db5566da17963f871be554615
git apply /root/pre_state.patch
