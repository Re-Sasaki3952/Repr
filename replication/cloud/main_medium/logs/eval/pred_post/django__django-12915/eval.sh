#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4652f1f0aa459a7b980441d629648707c32e36bf >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4652f1f0aa459a7b980441d629648707c32e36bf
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/staticfiles/handlers.py b/django/contrib/staticfiles/handlers.py
--- a/django/contrib/staticfiles/handlers.py
+++ b/django/contrib/staticfiles/handlers.py
@@ -1,6 +1,8 @@
 from urllib.parse import urlparse
 from urllib.request import url2pathname
 
+from asgiref.sync import sync_to_async
+
 from django.conf import settings
 from django.contrib.staticfiles import utils
 from django.contrib.staticfiles.views import serve
@@ -52,6 +54,12 @@ def get_response(self, request):
         except Http404 as e:
             return response_for_exception(request, e)
 
+    async def get_response_async(self, request):
+        try:
+            return await sync_to_async(self.serve)(request)
+        except Http404 as e:
+            return await sync_to_async(response_for_exception)(request, e)
+
 
 class StaticFilesHandler(StaticFilesHandlerMixin, WSGIHandler):
     """

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12915.py b/tests/test_repro_agent_django__django-12915.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12915.py
@@ -0,0 +1,43 @@
+from pathlib import Path
+
+from asgiref.testing import ApplicationCommunicator
+
+from django.contrib.staticfiles.handlers import ASGIStaticFilesHandler
+from django.core.asgi import get_asgi_application
+from django.test import AsyncRequestFactory, SimpleTestCase, override_settings
+
+from staticfiles_tests.settings import TEST_SETTINGS
+
+
+@override_settings(
+    ROOT_URLCONF='asgi.urls',
+    INSTALLED_APPS=TEST_SETTINGS['INSTALLED_APPS'],
+    STATIC_URL=TEST_SETTINGS['STATIC_URL'],
+    STATICFILES_DIRS=TEST_SETTINGS['STATICFILES_DIRS'],
+)
+class ASGIStaticFilesHandlerTests(SimpleTestCase):
+    async_request_factory = AsyncRequestFactory()
+
+    async def test_static_asset_is_served(self):
+        application = ASGIStaticFilesHandler(get_asgi_application())
+        scope = self.async_request_factory._base_scope(path='/static/test.txt')
+        communicator = ApplicationCommunicator(application, scope)
+
+        await communicator.send_input({'type': 'http.request'})
+
+        response_start = await communicator.receive_output()
+        self.assertEqual(response_start['type'], 'http.response.start')
+        self.assertEqual(response_start['status'], 200)
+
+        body = b''
+        while True:
+            message = await communicator.receive_output()
+            self.assertEqual(message['type'], 'http.response.body')
+            body += message.get('body', b'')
+            if not message.get('more_body', False):
+                break
+
+        expected = Path(TEST_SETTINGS['STATICFILES_DIRS'][0]) / 'test.txt'
+        self.assertEqual(body, expected.read_bytes())
+
+        await communicator.wait()

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/staticfiles/handlers\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12915
cat coverage.cover
git checkout 4652f1f0aa459a7b980441d629648707c32e36bf
git apply /root/pre_state.patch
