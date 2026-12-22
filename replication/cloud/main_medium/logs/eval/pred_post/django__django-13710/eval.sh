#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 1bd6a7a0acc11e249fca11c017505ad39f15ebf6 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 1bd6a7a0acc11e249fca11c017505ad39f15ebf6
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/admin/options.py b/django/contrib/admin/options.py
--- a/django/contrib/admin/options.py
+++ b/django/contrib/admin/options.py
@@ -2037,10 +2037,13 @@ def __init__(self, parent_model, admin_site):
         self.opts = self.model._meta
         self.has_registered_model = admin_site.is_registered(self.model)
         super().__init__()
+        if self.verbose_name_plural is None:
+            if self.verbose_name is None:
+                self.verbose_name_plural = self.model._meta.verbose_name_plural
+            else:
+                self.verbose_name_plural = format_lazy('{}s', self.verbose_name)
         if self.verbose_name is None:
             self.verbose_name = self.model._meta.verbose_name
-        if self.verbose_name_plural is None:
-            self.verbose_name_plural = self.model._meta.verbose_name_plural
 
     @property
     def media(self):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13710.py b/tests/test_repro_agent_django__django-13710.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13710.py
@@ -0,0 +1,57 @@
+import sys
+from pathlib import Path
+
+from django.apps import apps
+from django.conf import settings
+from django.contrib.admin import ModelAdmin, TabularInline
+from django.contrib.auth.models import User
+from django.test import RequestFactory, TestCase, override_settings
+from django.urls import reverse
+
+# Make the test app importable when this file is run as a standalone module.
+TESTS_DIR = Path(__file__).resolve().parent
+if str(TESTS_DIR) not in sys.path:
+    sys.path.insert(0, str(TESTS_DIR))
+
+# Ensure the admin_inlines test app is installed before the test database is set up.
+if 'admin_inlines' not in settings.INSTALLED_APPS:
+    settings.INSTALLED_APPS = list(settings.INSTALLED_APPS) + ['admin_inlines']
+    apps.set_installed_apps(settings.INSTALLED_APPS)
+
+from admin_inlines.admin import site as admin_site
+from admin_inlines.models import ProfileCollection, VerboseNameProfile
+
+
+@override_settings(ROOT_URLCONF='admin_inlines.urls')
+class TestInlineVerboseNamePlural(TestCase):
+    factory = RequestFactory()
+
+    @classmethod
+    def setUpTestData(cls):
+        cls.superuser = User.objects.create_superuser(
+            username='super',
+            email='super@example.com',
+            password='secret',
+        )
+
+    def test_inline_verbose_name_plural_defaults_to_verbose_name(self):
+        class CustomVerboseNameProfileInline(TabularInline):
+            model = VerboseNameProfile
+            verbose_name = 'Custom name'
+            # verbose_name_plural intentionally omitted.
+
+        class ProfileCollectionAdmin(ModelAdmin):
+            inlines = [CustomVerboseNameProfileInline]
+
+        modeladmin = ProfileCollectionAdmin(ProfileCollection, admin_site)
+
+        obj = ProfileCollection.objects.create()
+        url = reverse('admin:admin_inlines_profilecollection_change', args=(obj.pk,))
+        request = self.factory.get(url)
+        request.user = self.superuser
+
+        response = modeladmin.changeform_view(request, str(obj.pk))
+
+        self.assertContains(response, '<h2>Custom names</h2>')
+        self.assertContains(response, 'Add another Custom name')
+        self.assertNotContains(response, '<h2>Model with verbose name onlys</h2>')

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/admin/options\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13710
cat coverage.cover
git checkout 1bd6a7a0acc11e249fca11c017505ad39f15ebf6
git apply /root/pre_state.patch
