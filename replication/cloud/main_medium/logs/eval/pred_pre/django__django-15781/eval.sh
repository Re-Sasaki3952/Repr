#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 8d160f154f0240a423e83ffe0690e472f837373c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 8d160f154f0240a423e83ffe0690e472f837373c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15781.py b/tests/test_repro_agent_django__django-15781.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15781.py
@@ -0,0 +1,47 @@
+import os
+
+from admin_scripts.tests import AdminScriptTestCase
+
+
+class ManagementCommandHelpFormattingTests(AdminScriptTestCase):
+    def test_multiline_help_preserved_in_manage_help(self):
+        self.write_settings(
+            "settings.py",
+            apps=[
+                "django.contrib.auth",
+                "django.contrib.contenttypes",
+                "tzkt_app",
+            ],
+        )
+
+        app_dir = os.path.join(self.test_dir, "tzkt_app")
+        management_dir = os.path.join(app_dir, "management")
+        commands_dir = os.path.join(management_dir, "commands")
+        os.makedirs(commands_dir, exist_ok=True)
+
+        for package_dir in (app_dir, management_dir, commands_dir):
+            with open(os.path.join(package_dir, "__init__.py"), "w"):
+                pass
+
+        with open(os.path.join(commands_dir, "tzkt_import.py"), "w") as f:
+            f.write(
+                "from django.core.management.base import BaseCommand\n"
+                "\n"
+                "\n"
+                "class Command(BaseCommand):\n"
+                "    help = (\n"
+                "        \"Import a contract from tzkt.\\n\\n\"\n"
+                "        \"Example usage:\\n\"\n"
+                "        \"\\t./manage.py tzkt_import foo bar\"\n"
+                "    )\n"
+            )
+
+        out, err = self.run_manage(["help", "tzkt_import"])
+
+        self.assertIn(
+            "Import a contract from tzkt.\n\n"
+            "Example usage:\n"
+            "\t./manage.py tzkt_import foo bar",
+            out,
+        )
+        self.assertNoOutput(err)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/management/base\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15781
cat coverage.cover
git checkout 8d160f154f0240a423e83ffe0690e472f837373c
git apply /root/pre_state.patch
