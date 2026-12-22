#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d5276398046ce4a102776a1e67dcac2884d80dfe >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d5276398046ce4a102776a1e67dcac2884d80dfe
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/core/management/commands/sqlmigrate.py b/django/core/management/commands/sqlmigrate.py
--- a/django/core/management/commands/sqlmigrate.py
+++ b/django/core/management/commands/sqlmigrate.py
@@ -55,8 +55,9 @@ def handle(self, *args, **options):
                 migration_name, app_label))
         targets = [(app_label, migration.name)]
 
-        # Show begin/end around output only for atomic migrations
-        self.output_transaction = migration.atomic
+        # Show begin/end around output for atomic migrations, if the database
+        # supports transactional DDL.
+        self.output_transaction = migration.atomic and connection.features.can_rollback_ddl
 
         # Make a plan that represents just the requested migrations and show SQL
         # for it

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11039.py b/tests/test_repro_agent_django__django-11039.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11039.py
@@ -0,0 +1,40 @@
+import io
+from unittest import mock
+
+from django.core.management import call_command
+from django.db import connection
+from django.db.migrations.executor import MigrationExecutor
+from django.test import TestCase, override_settings
+
+
+class SqlmigrateTransactionalDDLTests(TestCase):
+    @override_settings(
+        INSTALLED_APPS=["migrations"],
+        MIGRATION_MODULES={"migrations": "migrations.test_migrations"},
+    )
+    def test_sqlmigrate_does_not_wrap_atomic_migration_when_backend_cannot_rollback_ddl(self):
+        """
+        sqlmigrate shouldn't emit BEGIN/COMMIT wrappers when the backend
+        cannot rollback DDL, even if the migration itself is atomic.
+        """
+        out = io.StringIO()
+
+        # Avoid SQLite schema-editor behavior so the test exercises only the
+        # transaction-wrapper decision made by sqlmigrate.
+        with mock.patch.object(connection.features, "can_rollback_ddl", False):
+            with mock.patch.object(
+                MigrationExecutor,
+                "collect_sql",
+                return_value=["SELECT 1;"],
+            ) as mocked_collect_sql:
+                call_command("sqlmigrate", "migrations", "0001", stdout=out)
+
+        output = out.getvalue().lower()
+        queries = [line.strip() for line in output.splitlines()]
+
+        self.assertIn("select 1;", output)
+        if connection.ops.start_transaction_sql():
+            self.assertNotIn(connection.ops.start_transaction_sql().lower(), queries)
+        self.assertNotIn(connection.ops.end_transaction_sql().lower(), queries)
+
+        mocked_collect_sql.assert_called_once()

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/management/commands/sqlmigrate\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11039
cat coverage.cover
git checkout d5276398046ce4a102776a1e67dcac2884d80dfe
git apply /root/pre_state.patch
