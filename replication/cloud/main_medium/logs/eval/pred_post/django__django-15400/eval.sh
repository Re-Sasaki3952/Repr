#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4c76ffc2d6c77c850b4bef8d9acc197d11c47937 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4c76ffc2d6c77c850b4bef8d9acc197d11c47937
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/utils/functional.py b/django/utils/functional.py
--- a/django/utils/functional.py
+++ b/django/utils/functional.py
@@ -432,6 +432,12 @@ def __deepcopy__(self, memo):
             return result
         return copy.deepcopy(self._wrapped, memo)
 
+    __add__ = new_method_proxy(operator.add)
+
+    @new_method_proxy
+    def __radd__(self, other):
+        return other + self
+
 
 def partition(predicate, values):
     """

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15400.py b/tests/test_repro_agent_django__django-15400.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15400.py
@@ -0,0 +1,21 @@
+from django.test import SimpleTestCase
+from django.utils.functional import SimpleLazyObject, empty
+
+
+class SimpleLazyObjectReverseAddTests(SimpleTestCase):
+    def test_reverse_add_evaluates_lazy_object_once(self):
+        calls = {"count": 0}
+
+        def setup():
+            calls["count"] += 1
+            return 2
+
+        lazy_obj = SimpleLazyObject(setup)
+
+        self.assertIs(lazy_obj._wrapped, empty)
+
+        self.assertEqual(1 + lazy_obj, 3)
+
+        self.assertEqual(calls["count"], 1)
+        self.assertIsNot(lazy_obj._wrapped, empty)
+        self.assertEqual(lazy_obj._wrapped, 2)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/utils/functional\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15400
cat coverage.cover
git checkout 4c76ffc2d6c77c850b4bef8d9acc197d11c47937
git apply /root/pre_state.patch
