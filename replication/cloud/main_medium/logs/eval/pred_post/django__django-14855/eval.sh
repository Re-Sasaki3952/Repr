#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 475cffd1d64c690cdad16ede4d5e81985738ceb4 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 475cffd1d64c690cdad16ede4d5e81985738ceb4
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/admin/helpers.py b/django/contrib/admin/helpers.py
--- a/django/contrib/admin/helpers.py
+++ b/django/contrib/admin/helpers.py
@@ -209,7 +209,11 @@ def get_admin_url(self, remote_field, remote_obj):
             remote_field.model._meta.model_name,
         )
         try:
-            url = reverse(url_name, args=[quote(remote_obj.pk)])
+            url = reverse(
+                url_name,
+                args=[quote(remote_obj.pk)],
+                current_app=self.model_admin.admin_site.name,
+            )
             return format_html('<a href="{}">{}</a>', url, remote_obj)
         except NoReverseMatch:
             return str(remote_obj)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14855.py b/tests/test_repro_agent_django__django-14855.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14855.py
@@ -0,0 +1,70 @@
+import sys
+import types
+
+from django.contrib import admin
+from django.contrib.auth.admin import UserAdmin
+from django.contrib.auth.models import User
+from django.db import models
+from django.test import TestCase, override_settings
+from django.urls import clear_url_caches, path, reverse
+
+
+class ReadOnlyRelated(models.Model):
+    user = models.ForeignKey(User, models.CASCADE)
+    name = models.CharField(max_length=20)
+
+    class Meta:
+        app_label = 'auth'
+        db_table = 'auth_readonly_related_14855'
+
+    def __str__(self):
+        return self.name
+
+
+class ReadOnlyRelatedAdmin(admin.ModelAdmin):
+    readonly_fields = ('user',)
+
+
+custom_site = admin.AdminSite(name='namespaced_admin')
+if not custom_site.is_registered(User):
+    custom_site.register(User, UserAdmin)
+custom_site.register(ReadOnlyRelated, ReadOnlyRelatedAdmin)
+
+if not admin.site.is_registered(User):
+    admin.site.register(User, UserAdmin)
+
+urlpatterns_module = types.ModuleType('repro_agent_urls_14855')
+urlpatterns_module.urlpatterns = [
+    path('admin/', admin.site.urls),
+    path('custom-admin/', custom_site.urls),
+]
+sys.modules['repro_agent_urls_14855'] = urlpatterns_module
+clear_url_caches()
+
+
+@override_settings(ROOT_URLCONF='repro_agent_urls_14855')
+class ReadonlyForeignKeyCustomAdminSiteRegressionTest(TestCase):
+    @classmethod
+    def setUpTestData(cls):
+        cls.superuser = User.objects.create_superuser(
+            username='super',
+            password='secret',
+            email='super@example.com',
+        )
+
+    def setUp(self):
+        self.client.force_login(self.superuser)
+
+    def test_readonly_foreignkey_link_uses_custom_admin_site_namespace(self):
+        obj = ReadOnlyRelated.objects.create(user=self.superuser, name='example')
+
+        response = self.client.get(
+            reverse('namespaced_admin:auth_readonlyrelated_change', args=(obj.pk,))
+        )
+
+        user_url = reverse('namespaced_admin:auth_user_change', args=(self.superuser.pk,))
+        self.assertContains(
+            response,
+            '<div class="readonly"><a href="%s">super</a></div>' % user_url,
+            html=True,
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/admin/helpers\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14855
cat coverage.cover
git checkout 475cffd1d64c690cdad16ede4d5e81985738ceb4
git apply /root/pre_state.patch
