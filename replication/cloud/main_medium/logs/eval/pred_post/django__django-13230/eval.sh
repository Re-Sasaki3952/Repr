#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 184a6eebb0ef56d5f1b1315a8e666830e37f3f81 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 184a6eebb0ef56d5f1b1315a8e666830e37f3f81
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/syndication/views.py b/django/contrib/syndication/views.py
--- a/django/contrib/syndication/views.py
+++ b/django/contrib/syndication/views.py
@@ -212,6 +212,7 @@ def get_feed(self, obj, request):
                 author_name=author_name,
                 author_email=author_email,
                 author_link=author_link,
+                comments=self._get_dynamic_attr('item_comments', item),
                 categories=self._get_dynamic_attr('item_categories', item),
                 item_copyright=self._get_dynamic_attr('item_copyright', item),
                 **self.item_extra_kwargs(item)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13230.py b/tests/test_repro_agent_django__django-13230.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13230.py
@@ -0,0 +1,54 @@
+import sys
+import types
+from xml.dom import minidom
+
+from django.contrib.syndication import views
+from django.test import TestCase, override_settings
+from django.urls import path
+
+
+class SimpleItem:
+    def __str__(self):
+        return "Test item"
+
+
+class ItemCommentsFeed(views.Feed):
+    title = "Test feed"
+    link = "/feed/"
+    description = "A feed used to test item_comments support."
+
+    def items(self):
+        return [SimpleItem()]
+
+    def item_link(self, item):
+        return "/items/1/"
+
+    def item_comments(self, item):
+        return "http://example.com/comments/1/"
+
+
+# Create a synthetic URLconf module so the test is self-contained.
+URLCONF_MODULE_NAME = "repro_item_comments_urlconf"
+urlconf_module = types.ModuleType(URLCONF_MODULE_NAME)
+urlconf_module.urlpatterns = [
+    path("feed/", ItemCommentsFeed()),
+]
+sys.modules[URLCONF_MODULE_NAME] = urlconf_module
+
+
+@override_settings(ROOT_URLCONF=URLCONF_MODULE_NAME)
+class SyndicationItemCommentsTests(TestCase):
+    def test_item_comments_are_forwarded_to_rss_feed(self):
+        response = self.client.get("/feed/")
+        self.assertEqual(response.status_code, 200)
+
+        doc = minidom.parseString(response.content)
+        items = doc.getElementsByTagName("item")
+        self.assertEqual(len(items), 1)
+
+        comments = items[0].getElementsByTagName("comments")
+        self.assertEqual(len(comments), 1)
+        self.assertEqual(
+            comments[0].firstChild.wholeText,
+            "http://example.com/comments/1/",
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/syndication/views\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13230
cat coverage.cover
git checkout 184a6eebb0ef56d5f1b1315a8e666830e37f3f81
git apply /root/pre_state.patch
