#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 16218c20606d8cd89c5393970c83da04598a3e04 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 16218c20606d8cd89c5393970c83da04598a3e04
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/core/exceptions.py b/django/core/exceptions.py
--- a/django/core/exceptions.py
+++ b/django/core/exceptions.py
@@ -1,6 +1,9 @@
 """
 Global Django exception and warning classes.
 """
+import operator
+
+from django.utils.hashable import make_hashable
 
 
 class FieldDoesNotExist(Exception):
@@ -182,6 +185,23 @@ def __str__(self):
     def __repr__(self):
         return 'ValidationError(%s)' % self
 
+    def __eq__(self, other):
+        if not isinstance(other, ValidationError):
+            return NotImplemented
+        return hash(self) == hash(other)
+
+    def __hash__(self):
+        # Ignore params and messages ordering.
+        if hasattr(self, 'message'):
+            return hash((
+                self.message,
+                self.code,
+                tuple(sorted(make_hashable(self.params))) if self.params else None,
+            ))
+        if hasattr(self, 'error_dict'):
+            return hash(tuple(sorted(make_hashable(self.error_dict))))
+        return hash(tuple(sorted(self.error_list, key=operator.attrgetter('message'))))
+
 
 class EmptyResultSet(Exception):
     """A database query predicate is impossible."""

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13220.py b/tests/test_repro_agent_django__django-13220.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13220.py
@@ -0,0 +1,19 @@
+import unittest
+
+from django.core.exceptions import NON_FIELD_ERRORS, ValidationError
+
+
+class TestValidationError(unittest.TestCase):
+    def test_validation_error_equality_is_order_insensitive(self):
+        error1_data = {}
+        error1_data["field"] = ["E1", "E2"]
+        error1_data[NON_FIELD_ERRORS] = ["N1", "N2"]
+
+        error2_data = {}
+        error2_data[NON_FIELD_ERRORS] = ["N2", "N1"]
+        error2_data["field"] = ["E2", "E1"]
+
+        error1 = ValidationError(error1_data)
+        error2 = ValidationError(error2_data)
+
+        self.assertEqual(error1, error2)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/exceptions\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13220
cat coverage.cover
git checkout 16218c20606d8cd89c5393970c83da04598a3e04
git apply /root/pre_state.patch
