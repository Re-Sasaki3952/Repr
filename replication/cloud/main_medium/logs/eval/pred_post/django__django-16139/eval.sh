#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d559cb02da30f74debbb1fc3a46de0df134d2d80 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d559cb02da30f74debbb1fc3a46de0df134d2d80
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/auth/forms.py b/django/contrib/auth/forms.py
--- a/django/contrib/auth/forms.py
+++ b/django/contrib/auth/forms.py
@@ -163,7 +163,9 @@ def __init__(self, *args, **kwargs):
         super().__init__(*args, **kwargs)
         password = self.fields.get("password")
         if password:
-            password.help_text = password.help_text.format("../password/")
+            password.help_text = password.help_text.format(
+                f"../../{self.instance.pk}/password/"
+            )
         user_permissions = self.fields.get("user_permissions")
         if user_permissions:
             user_permissions.queryset = user_permissions.queryset.select_related(

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16139.py b/tests/test_repro_agent_django__django-16139.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16139.py
@@ -0,0 +1,56 @@
+import re
+from urllib.parse import urljoin
+
+from django.contrib import admin
+from django.contrib.auth.admin import UserAdmin
+from django.contrib.auth.models import User
+from django.db import models
+from django.test import TestCase, override_settings
+from django.urls import path, reverse
+
+
+class UserByUsername(models.Model):
+    user = models.ForeignKey(User, models.CASCADE, to_field="username")
+
+    class Meta:
+        app_label = "auth"
+        managed = False
+        db_table = "test_repro_agent_django__django_16139_userbyusername"
+
+
+site = admin.AdminSite(name="custom_user_admin")
+site.register(User, UserAdmin)
+site.register(UserByUsername)
+
+urlpatterns = [
+    path("admin/", site.urls),
+]
+
+
+@override_settings(ROOT_URLCONF=__name__)
+class ReproToFieldUserAdminPasswordLinkTests(TestCase):
+    def test_user_admin_password_help_link_works_with_to_field(self):
+        user = User.objects.create_superuser(
+            username="tofielduser",
+            email="tofielduser@example.com",
+            password="test",
+        )
+        self.assertTrue(self.client.login(username="tofielduser", password="test"))
+
+        change_url = reverse("custom_user_admin:auth_user_change", args=(user.username,))
+        change_url_with_to_field = f"{change_url}?_to_field=username"
+
+        response = self.client.get(change_url_with_to_field)
+        self.assertEqual(response.status_code, 200)
+
+        help_text = response.context["adminform"].form.fields["password"].help_text
+        match = re.search(r'<a href="([^"]+)">this form</a>', help_text)
+        self.assertIsNotNone(match)
+
+        resolved_href = urljoin(change_url_with_to_field, match.group(1))
+        expected_password_change_url = reverse(
+            "custom_user_admin:auth_user_password_change", args=(user.pk,)
+        )
+
+        self.assertEqual(resolved_href, expected_password_change_url)
+        self.assertEqual(self.client.get(resolved_href).status_code, 200)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/auth/forms\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16139
cat coverage.cover
git checkout d559cb02da30f74debbb1fc3a46de0df134d2d80
git apply /root/pre_state.patch
