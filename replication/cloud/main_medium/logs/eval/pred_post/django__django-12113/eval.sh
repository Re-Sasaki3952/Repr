#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 62254c5202e80a68f4fe6572a2be46a3d953de1a >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 62254c5202e80a68f4fe6572a2be46a3d953de1a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/backends/sqlite3/creation.py b/django/db/backends/sqlite3/creation.py
--- a/django/db/backends/sqlite3/creation.py
+++ b/django/db/backends/sqlite3/creation.py
@@ -98,4 +98,6 @@ def test_db_signature(self):
         sig = [self.connection.settings_dict['NAME']]
         if self.is_in_memory_db(test_database_name):
             sig.append(self.connection.alias)
+        else:
+            sig.append(test_database_name)
         return tuple(sig)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12113.py b/tests/test_repro_agent_django__django-12113.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12113.py
@@ -0,0 +1,56 @@
+import os
+import tempfile
+
+from django.conf import settings
+
+# Force file-backed SQLite test databases so the test suite exercises the
+# persistent-db / --keepdb code path that triggers the locking bug.
+settings.DATABASES['default'].setdefault('TEST', {})['NAME'] = os.path.join(
+    tempfile.gettempdir(),
+    'django_repro_default.sqlite3',
+)
+settings.DATABASES['other'].setdefault('TEST', {})['NAME'] = os.path.join(
+    tempfile.gettempdir(),
+    'django_repro_other.sqlite3',
+)
+
+from django.contrib.auth.models import User
+from django.db import connections
+from django.test import TestCase, override_settings
+
+
+class Router:
+    target_db = None
+
+    def db_for_read(self, model, **hints):
+        return self.target_db
+
+    db_for_write = db_for_read
+
+
+@override_settings(DATABASE_ROUTERS=[f'{__name__}.Router'])
+class MultiDatabaseTests(TestCase):
+    databases = {'default', 'other'}
+
+    @classmethod
+    def setUpTestData(cls):
+        cls.superusers = {}
+        for db in connections:
+            Router.target_db = db
+            cls.superusers[db] = User.objects.create_superuser(
+                username='admin_%s' % db,
+                password='something',
+                email='test@test.org',
+            )
+
+    def test_superusers_created_in_each_database(self):
+        for db in connections:
+            with self.subTest(db=db):
+                username = 'admin_%s' % db
+                self.assertTrue(
+                    User.objects.using(db).filter(username=username).exists()
+                )
+                self.assertEqual(
+                    User.objects.using(db).get(username=username).email,
+                    'test@test.org',
+                )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/backends/sqlite3/creation\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12113
cat coverage.cover
git checkout 62254c5202e80a68f4fe6572a2be46a3d953de1a
git apply /root/pre_state.patch
