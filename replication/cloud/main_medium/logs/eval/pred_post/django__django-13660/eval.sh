#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 50c3ac6fa9b7c8a94a6d1dc87edf775e3bc4d575 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 50c3ac6fa9b7c8a94a6d1dc87edf775e3bc4d575
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/core/management/commands/shell.py b/django/core/management/commands/shell.py
--- a/django/core/management/commands/shell.py
+++ b/django/core/management/commands/shell.py
@@ -84,13 +84,13 @@ def python(self, options):
     def handle(self, **options):
         # Execute the command and exit.
         if options['command']:
-            exec(options['command'])
+            exec(options['command'], globals())
             return
 
         # Execute stdin if it has anything to read and exit.
         # Not supported on Windows due to select.select() limitations.
         if sys.platform != 'win32' and not sys.stdin.isatty() and select.select([sys.stdin], [], [], 0)[0]:
-            exec(sys.stdin.read())
+            exec(sys.stdin.read(), globals())
             return
 
         available_shells = [options['interface']] if options['interface'] else self.shells

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13660.py b/tests/test_repro_agent_django__django-13660.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13660.py
@@ -0,0 +1,17 @@
+import django
+from django.core.management import call_command
+from django.test import SimpleTestCase
+from django.test.utils import captured_stdout
+
+
+class ShellCommandTests(SimpleTestCase):
+    def test_command_option_uses_shared_globals(self):
+        command = (
+            "import django\n"
+            "def f():\n"
+            "    print(django.__version__)\n"
+            "f()"
+        )
+        with captured_stdout() as stdout:
+            call_command("shell", command=command)
+        self.assertEqual(stdout.getvalue().strip(), django.__version__)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/management/commands/shell\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13660
cat coverage.cover
git checkout 50c3ac6fa9b7c8a94a6d1dc87edf775e3bc4d575
git apply /root/pre_state.patch
