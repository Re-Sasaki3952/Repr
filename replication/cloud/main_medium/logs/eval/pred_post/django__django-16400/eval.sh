#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 0bd2c0c9015b53c41394a1c0989afbfd94dc2830 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 0bd2c0c9015b53c41394a1c0989afbfd94dc2830
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/auth/management/__init__.py b/django/contrib/auth/management/__init__.py
--- a/django/contrib/auth/management/__init__.py
+++ b/django/contrib/auth/management/__init__.py
@@ -95,11 +95,16 @@ def create_permissions(
         .values_list("content_type", "codename")
     )
 
-    perms = [
-        Permission(codename=codename, name=name, content_type=ct)
-        for ct, (codename, name) in searched_perms
-        if (ct.pk, codename) not in all_perms
-    ]
+    perms = []
+    for ct, (codename, name) in searched_perms:
+        if (ct.pk, codename) not in all_perms:
+            permission = Permission()
+            permission._state.db = using
+            permission.codename = codename
+            permission.name = name
+            permission.content_type = ct
+            perms.append(permission)
+
     Permission.objects.using(using).bulk_create(perms)
     if verbosity >= 2:
         for perm in perms:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16400.py b/tests/test_repro_agent_django__django-16400.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16400.py
@@ -0,0 +1,53 @@
+from django.contrib.auth.models import Permission
+from django.core.management import call_command
+from django.test import TransactionTestCase, override_settings
+
+
+class PermissionWriteRouter:
+    """
+    Router that fails only if auth.Permission creation asks the router where to
+    write. This keeps the test focused on the post_migrate permission creation
+    path triggered by migrate --database.
+    """
+
+    def db_for_read(self, model, **hints):
+        return None
+
+    def db_for_write(self, model, **hints):
+        if model._meta.label == "auth.Permission":
+            raise AssertionError(
+                "Unexpected router db_for_write(auth.Permission) during migrate."
+            )
+        return None
+
+    def allow_migrate(self, db, app_label, model_name=None, **hints):
+        return None
+
+
+class MigratePermissionRouterTests(TransactionTestCase):
+    available_apps = [
+        "django.contrib.auth",
+        "django.contrib.contenttypes",
+    ]
+    databases = {"default", "other"}
+
+    def test_migrate_other_database_creates_permissions_without_router_write(self):
+        """
+        Regression test for migrate --database leaking router usage while auth
+        permissions are created in post_migrate.
+
+        The selected database already has the required tables; we delete the auth
+        permissions on 'other' so post_migrate must recreate them. The operation
+        should stay bound to the explicit database alias and must not consult the
+        router when constructing auth.Permission rows.
+        """
+        Permission.objects.using("other").filter(content_type__app_label="auth").delete()
+
+        with override_settings(DATABASE_ROUTERS=[PermissionWriteRouter()]):
+            call_command("migrate", database="other", verbosity=0, interactive=False)
+
+        self.assertTrue(
+            Permission.objects.using("other")
+            .filter(content_type__app_label="auth", codename="add_user")
+            .exists()
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/auth/management/__init__\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16400
cat coverage.cover
git checkout 0bd2c0c9015b53c41394a1c0989afbfd94dc2830
git apply /root/pre_state.patch
