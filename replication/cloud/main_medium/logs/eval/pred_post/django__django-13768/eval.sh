#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 965d2d95c630939b53eb60d9c169f5dfc77ee0c6 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 965d2d95c630939b53eb60d9c169f5dfc77ee0c6
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/dispatch/dispatcher.py b/django/dispatch/dispatcher.py
--- a/django/dispatch/dispatcher.py
+++ b/django/dispatch/dispatcher.py
@@ -1,3 +1,4 @@
+import logging
 import threading
 import warnings
 import weakref
@@ -5,6 +6,8 @@
 from django.utils.deprecation import RemovedInDjango40Warning
 from django.utils.inspect import func_accepts_kwargs
 
+logger = logging.getLogger('django.dispatch')
+
 
 def _make_id(target):
     if hasattr(target, '__func__'):
@@ -208,6 +211,12 @@ def send_robust(self, sender, **named):
             try:
                 response = receiver(signal=self, sender=sender, **named)
             except Exception as err:
+                logger.error(
+                    'Error calling %s in Signal.send_robust() (%s)',
+                    receiver.__qualname__,
+                    err,
+                    exc_info=err,
+                )
                 responses.append((receiver, err))
             else:
                 responses.append((receiver, response))

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13768.py b/tests/test_repro_agent_django__django-13768.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13768.py
@@ -0,0 +1,26 @@
+from django.dispatch import Signal
+from django.test import SimpleTestCase
+
+
+class SignalSendRobustLoggingTests(SimpleTestCase):
+    def test_send_robust_logs_receiver_exception(self):
+        signal = Signal()
+
+        def failing_receiver(val, **kwargs):
+            raise ValueError("this")
+
+        signal.connect(failing_receiver)
+
+        with self.assertLogs("django.dispatch.dispatcher", level="ERROR") as cm:
+            result = signal.send_robust(sender=self, val="test")
+
+        self.assertEqual(len(result), 1)
+        self.assertIs(result[0][0], failing_receiver)
+        self.assertIsInstance(result[0][1], ValueError)
+        self.assertEqual(result[0][1].args, ("this",))
+
+        # The fixed implementation should log the receiver failure so that
+        # error monitoring tools can observe it.
+        self.assertTrue(cm.output)
+        self.assertTrue(any("ValueError: this" in line for line in cm.output))
+        self.assertTrue(any("Traceback (most recent call last):" in line for line in cm.output))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/dispatch/dispatcher\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13768
cat coverage.cover
git checkout 965d2d95c630939b53eb60d9c169f5dfc77ee0c6
git apply /root/pre_state.patch
