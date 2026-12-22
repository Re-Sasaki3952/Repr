#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 2f13c476abe4ba787b6cb71131818341911f43cc >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 2f13c476abe4ba787b6cb71131818341911f43cc
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/urls/resolvers.py b/django/urls/resolvers.py
--- a/django/urls/resolvers.py
+++ b/django/urls/resolvers.py
@@ -59,9 +59,16 @@ def __getitem__(self, index):
         return (self.func, self.args, self.kwargs)[index]
 
     def __repr__(self):
-        return "ResolverMatch(func=%s, args=%s, kwargs=%s, url_name=%s, app_names=%s, namespaces=%s, route=%s)" % (
-            self._func_path, self.args, self.kwargs, self.url_name,
-            self.app_names, self.namespaces, self.route,
+        if isinstance(self.func, functools.partial):
+            func = repr(self.func)
+        else:
+            func = self._func_path
+        return (
+            'ResolverMatch(func=%s, args=%r, kwargs=%r, url_name=%r, '
+            'app_names=%r, namespaces=%r, route=%r)' % (
+                func, self.args, self.kwargs, self.url_name,
+                self.app_names, self.namespaces, self.route,
+            )
         )
 
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14155.py b/tests/test_repro_agent_django__django-14155.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14155.py
@@ -0,0 +1,18 @@
+from django.test import SimpleTestCase, override_settings
+from django.urls import resolve
+
+from urlpatterns_reverse import views
+
+
+class ResolverMatchPartialReprTests(SimpleTestCase):
+    @override_settings(ROOT_URLCONF='urlpatterns_reverse.urls')
+    def test_repr_partial(self):
+        match = resolve('/partial/')
+
+        self.assertIs(match.func, views.empty_view)
+        self.assertEqual(
+            repr(match),
+            "ResolverMatch(func=urlpatterns_reverse.views.empty_view, "
+            "args=(), kwargs={}, url_name=partial, app_names=[], namespaces=[], "
+            "route=partial/)",
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/urls/resolvers\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14155
cat coverage.cover
git checkout 2f13c476abe4ba787b6cb71131818341911f43cc
git apply /root/pre_state.patch
