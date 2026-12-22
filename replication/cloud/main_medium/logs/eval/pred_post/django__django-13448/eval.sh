#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7b9596b974fb0ad1868b10c8c2174e10b72be403 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7b9596b974fb0ad1868b10c8c2174e10b72be403
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/backends/base/creation.py b/django/db/backends/base/creation.py
--- a/django/db/backends/base/creation.py
+++ b/django/db/backends/base/creation.py
@@ -58,7 +58,14 @@ def create_test_db(self, verbosity=1, autoclobber=False, serialize=True, keepdb=
         settings.DATABASES[self.connection.alias]["NAME"] = test_database_name
         self.connection.settings_dict["NAME"] = test_database_name
 
-        if self.connection.settings_dict['TEST']['MIGRATE']:
+        try:
+            if self.connection.settings_dict['TEST']['MIGRATE'] is False:
+                # Disable migrations for all apps.
+                old_migration_modules = settings.MIGRATION_MODULES
+                settings.MIGRATION_MODULES = {
+                    app.label: None
+                    for app in apps.get_app_configs()
+                }
             # We report migrate messages at one level lower than that
             # requested. This ensures we don't get flooded with messages during
             # testing (unless you really ask to be flooded).
@@ -69,6 +76,9 @@ def create_test_db(self, verbosity=1, autoclobber=False, serialize=True, keepdb=
                 database=self.connection.alias,
                 run_syncdb=True,
             )
+        finally:
+            if self.connection.settings_dict['TEST']['MIGRATE'] is False:
+                settings.MIGRATION_MODULES = old_migration_modules
 
         # We then serialize the current state of the database into a string
         # and store it on the connection. This slightly horrific process is so people

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13448.py b/tests/test_repro_agent_django__django-13448.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13448.py
@@ -0,0 +1,38 @@
+from unittest import mock
+
+from django.db.backends.base.creation import BaseDatabaseCreation
+from django.db.utils import ConnectionHandler
+from django.test import SimpleTestCase
+from django.test.runner import DiscoverRunner
+
+
+class SetupDatabasesMigrateFalseTests(SimpleTestCase):
+    def test_setup_databases_disables_serialization_when_migrate_is_false(self):
+        tested_connections = ConnectionHandler({
+            'default': {
+                'ENGINE': 'django.db.backends.sqlite3',
+                'NAME': ':memory:',
+                'TEST': {
+                    'MIGRATE': False,
+                    # SERIALIZE is intentionally left unspecified so it
+                    # defaults to True unless the test runner suppresses it.
+                },
+            },
+        })
+
+        runner = DiscoverRunner(verbosity=0)
+
+        with mock.patch('django.test.utils.connections', new=tested_connections), \
+                mock.patch.object(
+                    BaseDatabaseCreation,
+                    'create_test_db',
+                    return_value='test_db',
+                ) as mocked_create_test_db:
+            runner.setup_databases()
+
+        mocked_create_test_db.assert_called_once_with(
+            verbosity=0,
+            autoclobber=False,
+            serialize=False,
+            keepdb=False,
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/backends/base/creation\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13448
cat coverage.cover
git checkout 7b9596b974fb0ad1868b10c8c2174e10b72be403
git apply /root/pre_state.patch
