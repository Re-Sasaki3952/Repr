#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 1d0fa848e084cad62d0bb6bde3b51e4862558e57 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 1d0fa848e084cad62d0bb6bde3b51e4862558e57
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/core/cache/backends/filebased.py b/django/core/cache/backends/filebased.py
--- a/django/core/cache/backends/filebased.py
+++ b/django/core/cache/backends/filebased.py
@@ -90,10 +90,11 @@ def _delete(self, fname):
 
     def has_key(self, key, version=None):
         fname = self._key_to_file(key, version)
-        if os.path.exists(fname):
+        try:
             with open(fname, "rb") as f:
                 return not self._is_expired(f)
-        return False
+        except FileNotFoundError:
+            return False
 
     def _cull(self):
         """

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16379.py b/tests/test_repro_agent_django__django-16379.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16379.py
@@ -0,0 +1,54 @@
+import os
+import shutil
+import tempfile
+from unittest import mock
+
+from django.conf import settings
+from django.core.cache import cache
+from django.test import SimpleTestCase, override_settings
+from django.test.signals import setting_changed
+
+
+@override_settings(
+    CACHES={
+        "default": {
+            "BACKEND": "django.core.cache.backends.filebased.FileBasedCache",
+        }
+    }
+)
+class FileBasedCacheTOCTOURaceTests(SimpleTestCase):
+    def setUp(self):
+        self.dirname = tempfile.mkdtemp()
+        for cache_params in settings.CACHES.values():
+            cache_params["LOCATION"] = self.dirname
+        setting_changed.send(self.__class__, setting="CACHES", enter=False)
+
+    def tearDown(self):
+        cache.clear()
+        shutil.rmtree(self.dirname)
+
+    def test_add_survives_file_deleted_between_exists_and_open(self):
+        """
+        FileBasedCache.has_key() should treat a file that disappears between
+        os.path.exists() and open() as a cache miss instead of raising
+        FileNotFoundError.
+        """
+        key = "toctou-race-key"
+        cache.set(key, "old-value")
+        cache_file = cache._key_to_file(key)
+
+        original_exists = os.path.exists
+
+        def exists_and_delete(path):
+            if path == cache_file and original_exists(path):
+                os.remove(path)
+                return True
+            return original_exists(path)
+
+        with mock.patch(
+            "django.core.cache.backends.filebased.os.path.exists",
+            side_effect=exists_and_delete,
+        ):
+            self.assertTrue(cache.add(key, "new-value"))
+
+        self.assertEqual(cache.get(key), "new-value")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/cache/backends/filebased\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16379
cat coverage.cover
git checkout 1d0fa848e084cad62d0bb6bde3b51e4862558e57
git apply /root/pre_state.patch
