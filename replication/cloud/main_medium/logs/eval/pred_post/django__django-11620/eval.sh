#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 514efa3129792ec2abb2444f3e7aeb3f21a38386 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 514efa3129792ec2abb2444f3e7aeb3f21a38386
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/views/debug.py b/django/views/debug.py
--- a/django/views/debug.py
+++ b/django/views/debug.py
@@ -5,10 +5,10 @@
 from pathlib import Path
 
 from django.conf import settings
-from django.http import HttpResponse, HttpResponseNotFound
+from django.http import Http404, HttpResponse, HttpResponseNotFound
 from django.template import Context, Engine, TemplateDoesNotExist
 from django.template.defaultfilters import pprint
-from django.urls import Resolver404, resolve
+from django.urls import resolve
 from django.utils import timezone
 from django.utils.datastructures import MultiValueDict
 from django.utils.encoding import force_str
@@ -483,7 +483,7 @@ def technical_404_response(request, exception):
     caller = ''
     try:
         resolver_match = resolve(request.path)
-    except Resolver404:
+    except Http404:
         pass
     else:
         obj = resolver_match.func

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11620.py b/tests/test_repro_agent_django__django-11620.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11620.py
@@ -0,0 +1,24 @@
+from django.http import Http404
+from django.test import SimpleTestCase
+from django.test.utils import override_settings
+
+from urlpatterns.converters import DynamicConverter
+
+
+@override_settings(DEBUG=True, ROOT_URLCONF='urlpatterns.path_dynamic_urls')
+class ConversionExceptionHttp404Tests(SimpleTestCase):
+    def test_resolve_http404_in_converter_renders_technical_404(self):
+        original_to_python = DynamicConverter._dynamic_to_python
+
+        def raises_http404(value):
+            raise Http404('Testing technical 404.')
+
+        DynamicConverter._dynamic_to_python = raises_http404
+        try:
+            response = self.client.get('/dynamic/abc/')
+        finally:
+            DynamicConverter._dynamic_to_python = original_to_python
+
+        self.assertEqual(response.status_code, 404)
+        self.assertContains(response, 'Raised by:', status_code=404)
+        self.assertContains(response, 'Testing technical 404.', status_code=404)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/views/debug\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11620
cat coverage.cover
git checkout 514efa3129792ec2abb2444f3e7aeb3f21a38386
git apply /root/pre_state.patch
