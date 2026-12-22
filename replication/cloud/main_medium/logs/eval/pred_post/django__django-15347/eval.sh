#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7c4f3965098baad2396e24501e09237425a7bd6f >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7c4f3965098baad2396e24501e09237425a7bd6f
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/messages/storage/cookie.py b/django/contrib/messages/storage/cookie.py
--- a/django/contrib/messages/storage/cookie.py
+++ b/django/contrib/messages/storage/cookie.py
@@ -19,7 +19,7 @@ def default(self, obj):
             # Using 0/1 here instead of False/True to produce more compact json
             is_safedata = 1 if isinstance(obj.message, SafeData) else 0
             message = [self.message_key, is_safedata, obj.level, obj.message]
-            if obj.extra_tags:
+            if obj.extra_tags is not None:
                 message.append(obj.extra_tags)
             return message
         return super().default(obj)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15347.py b/tests/test_repro_agent_django__django-15347.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15347.py
@@ -0,0 +1,17 @@
+import json
+
+from django.contrib.messages import constants
+from django.contrib.messages.storage.base import Message
+from django.contrib.messages.storage.cookie import MessageDecoder, MessageEncoder
+from django.test import SimpleTestCase
+
+
+class MessagesExtraTagsSerializationTests(SimpleTestCase):
+    def test_empty_string_extra_tags_round_trip_preserved(self):
+        message = Message(constants.INFO, "Here is a message", extra_tags="")
+        encoded = MessageEncoder().encode(message)
+        decoded = json.loads(encoded, cls=MessageDecoder)
+
+        self.assertEqual(decoded.level, constants.INFO)
+        self.assertEqual(decoded.message, "Here is a message")
+        self.assertEqual(decoded.extra_tags, "")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/messages/storage/cookie\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15347
cat coverage.cover
git checkout 7c4f3965098baad2396e24501e09237425a7bd6f
git apply /root/pre_state.patch
