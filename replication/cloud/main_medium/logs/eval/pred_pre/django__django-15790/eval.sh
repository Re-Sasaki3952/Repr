#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD c627226d05dd52aef59447dcfb29cec2c2b11b8a >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff c627226d05dd52aef59447dcfb29cec2c2b11b8a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15790.py b/tests/test_repro_agent_django__django-15790.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15790.py
@@ -0,0 +1,23 @@
+from django.core.checks.templates import check_for_template_tags_with_the_same_name
+from django.test import SimpleTestCase, override_settings
+
+
+class CheckTemplateTagLibrariesWithSameNameRegressionTest(SimpleTestCase):
+    @override_settings(
+        INSTALLED_APPS=["check_framework.template_test_apps.same_tags_app_1"],
+        TEMPLATES=[
+            {
+                "BACKEND": "django.template.backends.django.DjangoTemplates",
+                "OPTIONS": {
+                    "libraries": {
+                        "same_tags": (
+                            "check_framework.template_test_apps.same_tags_app_1."
+                            "templatetags.same_tags"
+                        ),
+                    },
+                },
+            }
+        ],
+    )
+    def test_same_library_name_and_same_module_path_is_not_an_error(self):
+        self.assertEqual(check_for_template_tags_with_the_same_name(None), [])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/checks/templates\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15790
cat coverage.cover
git checkout c627226d05dd52aef59447dcfb29cec2c2b11b8a
git apply /root/pre_state.patch
