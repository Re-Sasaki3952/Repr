#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 5d674eac871a306405b0fbbaeb17bbeba9c68bf3 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 5d674eac871a306405b0fbbaeb17bbeba9c68bf3
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/urls/resolvers.py b/django/urls/resolvers.py
--- a/django/urls/resolvers.py
+++ b/django/urls/resolvers.py
@@ -158,8 +158,9 @@ def match(self, path):
             # If there are any named groups, use those as kwargs, ignoring
             # non-named groups. Otherwise, pass all non-named arguments as
             # positional arguments.
-            kwargs = {k: v for k, v in match.groupdict().items() if v is not None}
+            kwargs = match.groupdict()
             args = () if kwargs else match.groups()
+            kwargs = {k: v for k, v in kwargs.items() if v is not None}
             return path[match.end():], args, kwargs
         return None
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12184.py b/tests/test_repro_agent_django__django-12184.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12184.py
@@ -0,0 +1,20 @@
+from django.http import HttpResponse
+from django.test import SimpleTestCase, override_settings
+from django.urls import re_path
+
+
+def modules(request, format='html'):
+    return HttpResponse(format)
+
+
+urlpatterns = [
+    re_path(r'^module/(?P<format>(html|json|xml))?/?$', modules, name='modules'),
+]
+
+
+@override_settings(ROOT_URLCONF=__name__)
+class OptionalNamedURLParamTests(SimpleTestCase):
+    def test_optional_named_url_param_uses_default_when_missing(self):
+        response = self.client.get('/module/')
+        self.assertEqual(response.status_code, 200)
+        self.assertEqual(response.content, b'html')

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/urls/resolvers\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12184
cat coverage.cover
git checkout 5d674eac871a306405b0fbbaeb17bbeba9c68bf3
git apply /root/pre_state.patch
