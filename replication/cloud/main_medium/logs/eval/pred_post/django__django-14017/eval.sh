#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 466920f6d726eee90d5566e0a9948e92b33a122e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 466920f6d726eee90d5566e0a9948e92b33a122e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/query_utils.py b/django/db/models/query_utils.py
--- a/django/db/models/query_utils.py
+++ b/django/db/models/query_utils.py
@@ -40,7 +40,7 @@ def __init__(self, *args, _connector=None, _negated=False, **kwargs):
         super().__init__(children=[*args, *sorted(kwargs.items())], connector=_connector, negated=_negated)
 
     def _combine(self, other, conn):
-        if not isinstance(other, Q):
+        if not(isinstance(other, Q) or getattr(other, 'conditional', False) is True):
             raise TypeError(other)
 
         # If the other Q() is empty, ignore it and just use `self`.

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14017.py b/tests/test_repro_agent_django__django-14017.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14017.py
@@ -0,0 +1,18 @@
+from django.contrib.auth.models import User
+from django.db.models import Exists, OuterRef, Q
+from django.test import TestCase
+
+
+class QExistsCommutativityTests(TestCase):
+    @classmethod
+    def setUpTestData(cls):
+        User.objects.create_user(username="alice")
+        User.objects.create_user(username="bob")
+
+    def test_q_and_exists_boolean_combination_is_commutative(self):
+        is_self = User.objects.filter(pk=OuterRef("pk"))
+
+        self.assertCountEqual(
+            User.objects.filter(Q() & Exists(is_self)),
+            User.objects.filter(Exists(is_self)),
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/query_utils\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14017
cat coverage.cover
git checkout 466920f6d726eee90d5566e0a9948e92b33a122e
git apply /root/pre_state.patch
