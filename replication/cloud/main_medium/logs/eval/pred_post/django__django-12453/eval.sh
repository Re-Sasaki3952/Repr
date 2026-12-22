#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b330b918e979ea39a21d47b61172d112caf432c3 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b330b918e979ea39a21d47b61172d112caf432c3
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/backends/base/creation.py b/django/db/backends/base/creation.py
--- a/django/db/backends/base/creation.py
+++ b/django/db/backends/base/creation.py
@@ -6,6 +6,7 @@
 from django.conf import settings
 from django.core import serializers
 from django.db import router
+from django.db.transaction import atomic
 
 # The prefix to put on the default database name when creating
 # the test database.
@@ -126,8 +127,16 @@ def deserialize_db_from_string(self, data):
         the serialize_db_to_string() method.
         """
         data = StringIO(data)
-        for obj in serializers.deserialize("json", data, using=self.connection.alias):
-            obj.save()
+        # Load data in a transaction to handle forward references and cycles.
+        with atomic(using=self.connection.alias):
+            # Disable constraint checks, because some databases (MySQL) doesn't
+            # support deferred checks.
+            with self.connection.constraint_checks_disabled():
+                for obj in serializers.deserialize('json', data, using=self.connection.alias):
+                    obj.save()
+            # Manually check for any invalid keys that might have been added,
+            # because constraint checks were disabled.
+            self.connection.check_constraints()
 
     def _get_database_display_str(self, verbosity, database_name):
         """

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12453.py b/tests/test_repro_agent_django__django-12453.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12453.py
@@ -0,0 +1,60 @@
+from django.core import serializers
+from django.db import connection, models
+from django.test import TransactionTestCase
+
+
+class SerializedRollbackParent(models.Model):
+    name = models.CharField(max_length=20)
+
+    class Meta:
+        app_label = "auth"
+        default_permissions = ()
+
+
+class SerializedRollbackChild(models.Model):
+    name = models.CharField(max_length=20)
+    parent = models.ForeignKey("auth.SerializedRollbackParent", models.CASCADE)
+
+    class Meta:
+        app_label = "auth"
+        default_permissions = ()
+
+
+class SerializedRollbackOrderingTests(TransactionTestCase):
+    available_apps = ["django.contrib.auth", "django.contrib.contenttypes"]
+    serialized_rollback = True
+
+    @classmethod
+    def setUpClass(cls):
+        super().setUpClass()
+
+        parent = SerializedRollbackParent.objects.create(name="parent")
+        child = SerializedRollbackChild.objects.create(name="child", parent=parent)
+
+        # Replace the test-database snapshot with one that serializes the child
+        # before the parent, which is the problematic ordering for the restore
+        # path exercised by serialized_rollback.
+        cls._original_test_serialized_contents = getattr(
+            connection, "_test_serialized_contents", None
+        )
+        connection._test_serialized_contents = serializers.serialize("json", [child, parent])
+
+        # Leave the database empty so _fixture_setup() must restore from the
+        # serialized snapshot before the test body runs.
+        SerializedRollbackChild.objects.all().delete()
+        SerializedRollbackParent.objects.all().delete()
+
+    @classmethod
+    def tearDownClass(cls):
+        try:
+            connection._test_serialized_contents = cls._original_test_serialized_contents
+        finally:
+            super().tearDownClass()
+
+    def test_serialized_rollback_restores_fk_related_rows(self):
+        self.assertEqual(SerializedRollbackParent.objects.count(), 1)
+        self.assertEqual(SerializedRollbackChild.objects.count(), 1)
+        self.assertEqual(
+            SerializedRollbackChild.objects.get().parent_id,
+            SerializedRollbackParent.objects.get().pk,
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/backends/base/creation\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12453
cat coverage.cover
git checkout b330b918e979ea39a21d47b61172d112caf432c3
git apply /root/pre_state.patch
