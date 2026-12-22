#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD c5cd8783825b5f6384417dac5f3889b4210b7d08 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff c5cd8783825b5f6384417dac5f3889b4210b7d08
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/template/autoreload.py b/django/template/autoreload.py
--- a/django/template/autoreload.py
+++ b/django/template/autoreload.py
@@ -48,6 +48,8 @@ def watch_for_template_changes(sender, **kwargs):
 
 @receiver(file_changed, dispatch_uid='template_loaders_file_changed')
 def template_changed(sender, file_path, **kwargs):
+    if file_path.suffix == '.py':
+        return
     for template_dir in get_template_directories():
         if template_dir in file_path.parents:
             reset_loaders()

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15388.py b/tests/test_repro_agent_django__django-15388.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15388.py
@@ -0,0 +1,23 @@
+from pathlib import Path
+from unittest import mock
+
+from django.template import autoreload
+from django.test import SimpleTestCase, override_settings
+
+
+BASE_DIR = Path(__file__).resolve().parents[1]
+
+
+@override_settings(
+    TEMPLATES=[{
+        'BACKEND': 'django.template.backends.django.DjangoTemplates',
+        'DIRS': [BASE_DIR],
+        'OPTIONS': {},
+    }]
+)
+class TemplateAutoreloadRegressionTests(SimpleTestCase):
+    @mock.patch('django.template.autoreload.reset_loaders')
+    def test_non_template_file_under_base_dir_does_not_suppress_reload(self, mock_reset):
+        changed_file = BASE_DIR / 'django' / 'template' / 'autoreload.py'
+        self.assertIsNone(autoreload.template_changed(None, changed_file))
+        mock_reset.assert_not_called()

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/template/autoreload\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15388
cat coverage.cover
git checkout c5cd8783825b5f6384417dac5f3889b4210b7d08
git apply /root/pre_state.patch
