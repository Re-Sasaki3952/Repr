#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d90e34c61b27fba2527834806639eebbcfab9631 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d90e34c61b27fba2527834806639eebbcfab9631
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/views/static.py b/django/views/static.py
--- a/django/views/static.py
+++ b/django/views/static.py
@@ -129,12 +129,14 @@ def was_modified_since(header=None, mtime=0, size=0):
         if header is None:
             raise ValueError
         matches = re.match(r"^([^;]+)(; length=([0-9]+))?$", header, re.IGNORECASE)
+        if matches is None:
+            raise ValueError
         header_mtime = parse_http_date(matches[1])
         header_len = matches[3]
         if header_len and int(header_len) != size:
             raise ValueError
         if int(mtime) > header_mtime:
             raise ValueError
-    except (AttributeError, ValueError, OverflowError):
+    except (ValueError, OverflowError):
         return True
     return False

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15498.py b/tests/test_repro_agent_django__django-15498.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15498.py
@@ -0,0 +1,29 @@
+import mimetypes
+from os import path
+
+from django.test import SimpleTestCase, override_settings
+
+from view_tests.urls import media_dir
+
+
+@override_settings(DEBUG=True, ROOT_URLCONF="view_tests.urls")
+class EmptyIfModifiedSinceTests(SimpleTestCase):
+    def test_empty_if_modified_since_is_ignored(self):
+        response = self.client.get(
+            "/site_media/file.txt",
+            HTTP_IF_MODIFIED_SINCE="",
+        )
+
+        file_path = path.join(media_dir, "file.txt")
+        with open(file_path, "rb") as fp:
+            file_content = fp.read()
+
+        response_content = b"".join(response)
+
+        self.assertEqual(response.status_code, 200)
+        self.assertEqual(response_content, file_content)
+        self.assertEqual(len(file_content), int(response.headers["Content-Length"]))
+        self.assertEqual(
+            mimetypes.guess_type(file_path)[0] or "application/octet-stream",
+            response.headers["Content-Type"],
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/views/static\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15498
cat coverage.cover
git checkout d90e34c61b27fba2527834806639eebbcfab9631
git apply /root/pre_state.patch
