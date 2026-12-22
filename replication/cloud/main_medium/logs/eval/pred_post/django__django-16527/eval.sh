#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD bd366ca2aeffa869b7dbc0b0aa01caea75e6dc31 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff bd366ca2aeffa869b7dbc0b0aa01caea75e6dc31
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/admin/templatetags/admin_modify.py b/django/contrib/admin/templatetags/admin_modify.py
--- a/django/contrib/admin/templatetags/admin_modify.py
+++ b/django/contrib/admin/templatetags/admin_modify.py
@@ -100,7 +100,7 @@ def submit_row(context):
                 and context.get("show_delete", True)
             ),
             "show_save_as_new": not is_popup
-            and has_change_permission
+            and has_add_permission
             and change
             and save_as,
             "show_save_and_add_another": can_save_and_add_another,

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16527.py b/tests/test_repro_agent_django__django-16527.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16527.py
@@ -0,0 +1,66 @@
+from django.contrib import admin
+from django.contrib.admin import AdminSite, ModelAdmin
+from django.contrib.auth import get_permission_codename
+from django.contrib.auth.models import Group, Permission, User
+from django.contrib.contenttypes.models import ContentType
+from django.test import TestCase, override_settings
+from django.urls import path, reverse
+
+
+class GroupAdminWithSaveAs(admin.ModelAdmin):
+    save_as = True
+
+
+custom_admin_site = AdminSite(name="repro_admin")
+custom_admin_site.register(Group, GroupAdminWithSaveAs)
+
+urlpatterns = [
+    path("admin/", custom_admin_site.urls),
+]
+
+
+@override_settings(
+    ROOT_URLCONF=__name__,
+    TEMPLATES=[
+        {
+            "BACKEND": "django.template.backends.django.DjangoTemplates",
+            "APP_DIRS": True,
+            "OPTIONS": {
+                "context_processors": [
+                    "django.template.context_processors.request",
+                    "django.contrib.auth.context_processors.auth",
+                    "django.contrib.messages.context_processors.messages",
+                ],
+            },
+        },
+    ],
+)
+class SaveAsNewPermissionRegressionTest(TestCase):
+    @classmethod
+    def setUpTestData(cls):
+        cls.group = Group.objects.create(name="Editors")
+
+        cls.change_only_user = User.objects.create_user(
+            username="change_only",
+            password="secret",
+            is_staff=True,
+        )
+        change_permission = Permission.objects.get(
+            content_type=ContentType.objects.get_for_model(Group),
+            codename=get_permission_codename("change", Group._meta),
+        )
+        cls.change_only_user.user_permissions.add(change_permission)
+
+    def test_change_form_does_not_expose_save_as_new_without_add_permission(self):
+        """
+        A user who can change an object but cannot add new objects should not
+        see the "Save as new" control on the admin change form.
+        """
+        self.client.force_login(self.change_only_user)
+        response = self.client.get(
+            reverse("repro_admin:auth_group_change", args=(self.group.pk,))
+        )
+
+        self.assertEqual(response.status_code, 200)
+        self.assertFalse(response.context["show_save_as_new"])
+        self.assertNotContains(response, 'name="_saveasnew"')

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/admin/templatetags/admin_modify\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16527
cat coverage.cover
git checkout bd366ca2aeffa869b7dbc0b0aa01caea75e6dc31
git apply /root/pre_state.patch
