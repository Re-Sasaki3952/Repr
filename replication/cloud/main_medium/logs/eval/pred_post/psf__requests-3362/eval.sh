#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 36453b95b13079296776d11b09cab2567ea3e703 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 36453b95b13079296776d11b09cab2567ea3e703
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install .
git apply -v - <<'EOF_114329324912'
diff --git a/requests/utils.py b/requests/utils.py
--- a/requests/utils.py
+++ b/requests/utils.py
@@ -358,13 +358,20 @@ def get_encoding_from_headers(headers):
 
 def stream_decode_response_unicode(iterator, r):
     """Stream decodes a iterator."""
+    encoding = r.encoding
 
-    if r.encoding is None:
-        for item in iterator:
-            yield item
-        return
+    if encoding is None:
+        encoding = r.apparent_encoding
+
+    try:
+        decoder = codecs.getincrementaldecoder(encoding)(errors='replace')
+    except (LookupError, TypeError):
+        # A LookupError is raised if the encoding was not found which could
+        # indicate a misspelling or similar mistake.
+        #
+        # A TypeError can be raised if encoding is None
+        raise UnicodeError("Unable to decode contents with encoding %s." % encoding)
 
-    decoder = codecs.getincrementaldecoder(r.encoding)(errors='replace')
     for chunk in iterator:
         rv = decoder.decode(chunk)
         if rv:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/test_repro_agent_psf__requests-3362.py b/test_repro_agent_psf__requests-3362.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/test_repro_agent_psf__requests-3362.py
@@ -0,0 +1,15 @@
+import io
+
+import requests
+
+
+class TestRequests(object):
+    def test_iter_content_decode_unicode_without_charset_for_json(self):
+        response = requests.Response()
+        response.headers['Content-Type'] = 'application/json'
+        response.raw = io.BytesIO(b'{"message": "hello"}')
+
+        chunk = next(response.iter_content(16 * 1024, decode_unicode=True))
+
+        assert isinstance(chunk, str)
+        assert chunk == '{"message": "hello"}'

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(requests/utils\.py)' -m pytest --no-header -rA  -p no:cacheprovider test_repro_agent_psf__requests-3362.py
cat coverage.cover
git checkout 36453b95b13079296776d11b09cab2567ea3e703
git apply /root/pre_state.patch
