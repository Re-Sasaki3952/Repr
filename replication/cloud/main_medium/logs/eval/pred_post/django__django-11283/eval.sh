#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 08a4ee06510ae45562c228eefbdcaac84bd38c7a >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 08a4ee06510ae45562c228eefbdcaac84bd38c7a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/auth/migrations/0011_update_proxy_permissions.py b/django/contrib/auth/migrations/0011_update_proxy_permissions.py
--- a/django/contrib/auth/migrations/0011_update_proxy_permissions.py
+++ b/django/contrib/auth/migrations/0011_update_proxy_permissions.py
@@ -1,5 +1,18 @@
-from django.db import migrations
+import sys
+
+from django.core.management.color import color_style
+from django.db import migrations, transaction
 from django.db.models import Q
+from django.db.utils import IntegrityError
+
+WARNING = """
+    A problem arose migrating proxy model permissions for {old} to {new}.
+
+      Permission(s) for {new} already existed.
+      Codenames Q: {query}
+
+    Ensure to audit ALL permissions for {old} and {new}.
+"""
 
 
 def update_proxy_model_permissions(apps, schema_editor, reverse=False):
@@ -7,6 +20,7 @@ def update_proxy_model_permissions(apps, schema_editor, reverse=False):
     Update the content_type of proxy model permissions to use the ContentType
     of the proxy model.
     """
+    style = color_style()
     Permission = apps.get_model('auth', 'Permission')
     ContentType = apps.get_model('contenttypes', 'ContentType')
     for Model in apps.get_models():
@@ -24,10 +38,16 @@ def update_proxy_model_permissions(apps, schema_editor, reverse=False):
         proxy_content_type = ContentType.objects.get_for_model(Model, for_concrete_model=False)
         old_content_type = proxy_content_type if reverse else concrete_content_type
         new_content_type = concrete_content_type if reverse else proxy_content_type
-        Permission.objects.filter(
-            permissions_query,
-            content_type=old_content_type,
-        ).update(content_type=new_content_type)
+        try:
+            with transaction.atomic():
+                Permission.objects.filter(
+                    permissions_query,
+                    content_type=old_content_type,
+                ).update(content_type=new_content_type)
+        except IntegrityError:
+            old = '{}_{}'.format(old_content_type.app_label, old_content_type.model)
+            new = '{}_{}'.format(new_content_type.app_label, new_content_type.model)
+            sys.stdout.write(style.WARNING(WARNING.format(old=old, new=new, query=permissions_query)))
 
 
 def revert_proxy_model_permissions(apps, schema_editor):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11283.py b/tests/test_repro_agent_django__django-11283.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11283.py
@@ -0,0 +1,74 @@
+from importlib import import_module
+
+from django.apps import apps
+from django.contrib.auth.models import Permission, User
+from django.contrib.contenttypes.models import ContentType
+from django.test import TestCase
+
+
+class UserProxy(User):
+    class Meta:
+        proxy = True
+        app_label = 'auth'
+        permissions = (
+            ('use_different_app_label', 'May use a different app label'),
+        )
+
+
+update_proxy_permissions = import_module(
+    'django.contrib.auth.migrations.0011_update_proxy_permissions'
+)
+
+
+class UpdateProxyPermissionsRegressionTests(TestCase):
+    available_apps = [
+        'django.contrib.auth',
+        'django.contrib.contenttypes',
+    ]
+
+    def test_update_proxy_permissions_handles_existing_proxy_permissions(self):
+        """
+        Regression test for auth.0011_update_proxy_permissions.
+
+        The migration should not crash if proxy permissions already exist under
+        the destination content type. It should complete successfully and leave
+        exactly one permission per codename, pointing at the proxy content type.
+        """
+        Permission.objects.all().delete()
+
+        concrete_content_type = ContentType.objects.get_for_model(UserProxy)
+        proxy_content_type = ContentType.objects.get_for_model(
+            UserProxy, for_concrete_model=False
+        )
+
+        proxy_opts = UserProxy._meta
+        permissions = [
+            (
+                '%s_%s' % (action, proxy_opts.model_name),
+                'Can %s %s' % (action, proxy_opts.model_name),
+            )
+            for action in proxy_opts.default_permissions
+        ]
+        permissions.extend(proxy_opts.permissions)
+
+        # Create both the historical concrete-model permissions and the already
+        # existing proxy-model permissions with the same codenames.
+        for codename, name in permissions:
+            Permission.objects.create(
+                content_type=concrete_content_type,
+                codename=codename,
+                name=name,
+            )
+            Permission.objects.create(
+                content_type=proxy_content_type,
+                codename=codename,
+                name=name,
+            )
+
+        update_proxy_permissions.update_proxy_model_permissions(apps, None)
+
+        for codename, _ in permissions:
+            with self.subTest(codename=codename):
+                qs = Permission.objects.filter(codename=codename)
+                self.assertEqual(qs.count(), 1)
+                self.assertEqual(qs.get().content_type, proxy_content_type)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/auth/migrations/0011_update_proxy_permissions\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11283
cat coverage.cover
git checkout 08a4ee06510ae45562c228eefbdcaac84bd38c7a
git apply /root/pre_state.patch
