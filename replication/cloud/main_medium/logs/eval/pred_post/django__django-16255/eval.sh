#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 444b6da7cc229a58a2c476a52e45233001dc7073 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 444b6da7cc229a58a2c476a52e45233001dc7073
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/sitemaps/__init__.py b/django/contrib/sitemaps/__init__.py
--- a/django/contrib/sitemaps/__init__.py
+++ b/django/contrib/sitemaps/__init__.py
@@ -167,7 +167,7 @@ def get_latest_lastmod(self):
             return None
         if callable(self.lastmod):
             try:
-                return max([self.lastmod(item) for item in self.items()])
+                return max([self.lastmod(item) for item in self.items()], default=None)
             except TypeError:
                 return None
         else:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16255.py b/tests/test_repro_agent_django__django-16255.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16255.py
@@ -0,0 +1,44 @@
+import sys
+from types import ModuleType
+
+from django.contrib.sitemaps import Sitemap, views
+from django.test import TestCase, modify_settings, override_settings
+from django.urls import path
+
+
+class EmptyCallableLastmodSitemap(Sitemap):
+    def items(self):
+        return []
+
+    def lastmod(self, obj):
+        return obj
+
+
+urlconf_name = "repro_agent_django_16255_urlconf"
+urlconf = ModuleType(urlconf_name)
+urlconf.urlpatterns = [
+    path(
+        "index.xml",
+        views.index,
+        {"sitemaps": {"empty": EmptyCallableLastmodSitemap}},
+        name="django.contrib.sitemaps.views.index",
+    ),
+    path(
+        "sitemap-<section>.xml",
+        views.sitemap,
+        {"sitemaps": {"empty": EmptyCallableLastmodSitemap}},
+        name="django.contrib.sitemaps.views.sitemap",
+    ),
+]
+sys.modules[urlconf_name] = urlconf
+
+
+@modify_settings(INSTALLED_APPS={"append": "django.contrib.sitemaps"})
+@override_settings(ROOT_URLCONF=urlconf_name)
+class RegressEmptyCallableLastmodSitemapTests(TestCase):
+    def test_empty_callable_lastmod_sitemap_index(self):
+        response = self.client.get("/index.xml")
+
+        self.assertEqual(response.status_code, 200)
+        self.assertNotIn("<lastmod>", response.content.decode())
+        self.assertNotIn("Last-Modified", response.headers)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/sitemaps/__init__\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16255
cat coverage.cover
git checkout 444b6da7cc229a58a2c476a52e45233001dc7073
git apply /root/pre_state.patch
