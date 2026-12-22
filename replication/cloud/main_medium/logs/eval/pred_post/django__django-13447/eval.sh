#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 0456d3e42795481a186db05719300691fe2a1029 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 0456d3e42795481a186db05719300691fe2a1029
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/admin/sites.py b/django/contrib/admin/sites.py
--- a/django/contrib/admin/sites.py
+++ b/django/contrib/admin/sites.py
@@ -461,6 +461,7 @@ def _build_app_dict(self, request, label=None):
 
             info = (app_label, model._meta.model_name)
             model_dict = {
+                'model': model,
                 'name': capfirst(model._meta.verbose_name_plural),
                 'object_name': model._meta.object_name,
                 'perms': perms,

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13447.py b/tests/test_repro_agent_django__django-13447.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13447.py
@@ -0,0 +1,34 @@
+from django.contrib import admin
+from django.contrib.auth.models import User
+from django.test import RequestFactory, TestCase, override_settings
+from django.urls import path
+
+site = admin.AdminSite(name="test_adminsite")
+site.register(User)
+
+urlpatterns = [
+    path("test_admin/admin/", site.urls),
+]
+
+
+@override_settings(ROOT_URLCONF=__name__)
+class BuildAppDictRegressionTest(TestCase):
+    @classmethod
+    def setUpTestData(cls):
+        cls.superuser = User.objects.create_superuser(
+            username="super",
+            password="secret",
+            email="super@example.com",
+        )
+
+    def setUp(self):
+        self.request_factory = RequestFactory()
+
+    def test_build_app_dict_exposes_real_model_class(self):
+        request = self.request_factory.get("/test_admin/admin/")
+        request.user = self.superuser
+
+        app_dict = site.build_app_dict(request)
+
+        self.assertIn("auth", app_dict)
+        self.assertIs(app_dict["auth"]["models"][0]["model"], User)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/admin/sites\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13447
cat coverage.cover
git checkout 0456d3e42795481a186db05719300691fe2a1029
git apply /root/pre_state.patch
