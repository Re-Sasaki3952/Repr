#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 29345aecf6e8d53ccb3577a3762bb0c263f7558d >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 29345aecf6e8d53ccb3577a3762bb0c263f7558d
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/core/management/templates.py b/django/core/management/templates.py
--- a/django/core/management/templates.py
+++ b/django/core/management/templates.py
@@ -73,9 +73,9 @@ def handle(self, app_or_project, name, target=None, **options):
             except OSError as e:
                 raise CommandError(e)
         else:
-            if app_or_project == 'app':
-                self.validate_name(os.path.basename(target), 'directory')
             top_dir = os.path.abspath(os.path.expanduser(target))
+            if app_or_project == 'app':
+                self.validate_name(os.path.basename(top_dir), 'directory')
             if not os.path.exists(top_dir):
                 raise CommandError("Destination directory '%s' does not "
                                    "exist, please create it first." % top_dir)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14382.py b/tests/test_repro_agent_django__django-14382.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14382.py
@@ -0,0 +1,34 @@
+import os
+import shutil
+import tempfile
+from io import StringIO
+
+from django.core.management import call_command
+from django.test import SimpleTestCase
+
+
+class StartAppTrailingSlashTargetTests(SimpleTestCase):
+    def setUp(self):
+        super().setUp()
+        self._tmpdir = tempfile.TemporaryDirectory()
+        self.addCleanup(self._tmpdir.cleanup)
+        self.test_dir = self._tmpdir.name
+
+    def test_startapp_with_trailing_slash_target_directory(self):
+        # Create the destination directory first, then pass it with a trailing
+        # slash to exercise the basename() edge case.
+        target_dir = os.path.join(self.test_dir, 'apps', 'app1')
+        os.makedirs(target_dir)
+
+        cwd = os.getcwd()
+        try:
+            os.chdir(self.test_dir)
+            stdout = StringIO()
+            stderr = StringIO()
+            call_command('startapp', 'app1', 'apps/app1/', stdout=stdout, stderr=stderr)
+        finally:
+            os.chdir(cwd)
+
+        self.assertEqual(stdout.getvalue(), '')
+        self.assertEqual(stderr.getvalue(), '')
+        self.assertTrue(os.path.exists(os.path.join(target_dir, 'apps.py')))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/management/templates\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14382
cat coverage.cover
git checkout 29345aecf6e8d53ccb3577a3762bb0c263f7558d
git apply /root/pre_state.patch
