#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 580e644f24f1c5ae5b94784fb73a9953a178fd26 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 580e644f24f1c5ae5b94784fb73a9953a178fd26
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11564.py b/tests/test_repro_agent_django__django-11564.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11564.py
@@ -0,0 +1,25 @@
+from django.template import Context, Engine
+from django.test import SimpleTestCase, override_settings
+from django.test.utils import override_script_prefix
+
+
+@override_settings(INSTALLED_APPS=[], MEDIA_URL='/media/', STATIC_URL='/static/')
+class StaticTagTests(SimpleTestCase):
+    def test_static_and_media_prefix_include_script_name(self):
+        engine = Engine(
+            libraries={'static': 'django.templatetags.static'},
+        )
+        template = engine.from_string(
+            '{% load static %}'
+            '{% get_static_prefix %}|'
+            '{% get_media_prefix %}|'
+            '{% static "admin/base.css" %}'
+        )
+
+        with override_script_prefix('/prefix/'):
+            output = template.render(Context())
+
+        self.assertEqual(
+            output,
+            '/prefix/static/|/prefix/media/|/prefix/static/admin/base.css',
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/conf/__init__\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11564
cat coverage.cover
git checkout 580e644f24f1c5ae5b94784fb73a9953a178fd26
git apply /root/pre_state.patch
