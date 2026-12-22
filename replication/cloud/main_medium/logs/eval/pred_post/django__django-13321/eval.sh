#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 35b03788b0607c1f8d2b64e4fa9e1669b0907ea4 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 35b03788b0607c1f8d2b64e4fa9e1669b0907ea4
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/sessions/backends/base.py b/django/contrib/sessions/backends/base.py
--- a/django/contrib/sessions/backends/base.py
+++ b/django/contrib/sessions/backends/base.py
@@ -121,6 +121,15 @@ def decode(self, session_data):
             return signing.loads(session_data, salt=self.key_salt, serializer=self.serializer)
         # RemovedInDjango40Warning: when the deprecation ends, handle here
         # exceptions similar to what _legacy_decode() does now.
+        except signing.BadSignature:
+            try:
+                # Return an empty session if data is not in the pre-Django 3.1
+                # format.
+                return self._legacy_decode(session_data)
+            except Exception:
+                logger = logging.getLogger('django.security.SuspiciousSession')
+                logger.warning('Session data corrupted')
+                return {}
         except Exception:
             return self._legacy_decode(session_data)
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13321.py b/tests/test_repro_agent_django__django-13321.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13321.py
@@ -0,0 +1,27 @@
+from datetime import timedelta
+
+from django.contrib.auth.middleware import AuthenticationMiddleware
+from django.contrib.sessions.backends.db import SessionStore
+from django.contrib.sessions.models import Session
+from django.http import HttpResponse
+from django.test import RequestFactory, TestCase
+from django.utils import timezone
+
+
+class MalformedSessionDataTests(TestCase):
+    def test_malformed_db_session_data_does_not_crash_authentication_middleware(self):
+        session = SessionStore()
+        session.create()
+
+        Session.objects.filter(session_key=session.session_key).update(
+            session_data="invalid",
+            expire_date=timezone.now() + timedelta(days=1),
+        )
+
+        request = RequestFactory().get("/")
+        request.session = SessionStore(session_key=session.session_key)
+
+        middleware = AuthenticationMiddleware(lambda request: HttpResponse())
+        middleware(request)
+
+        self.assertTrue(request.user.is_anonymous)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/sessions/backends/base\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13321
cat coverage.cover
git checkout 35b03788b0607c1f8d2b64e4fa9e1669b0907ea4
git apply /root/pre_state.patch
