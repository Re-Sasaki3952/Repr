#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 2f72480fbd27896c986c45193e1603e35c0b19a7 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 2f72480fbd27896c986c45193e1603e35c0b19a7
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/lookups.py b/django/db/models/lookups.py
--- a/django/db/models/lookups.py
+++ b/django/db/models/lookups.py
@@ -1,5 +1,6 @@
 import itertools
 import math
+import warnings
 from copy import copy
 
 from django.core.exceptions import EmptyResultSet
@@ -9,6 +10,7 @@
 )
 from django.db.models.query_utils import RegisterLookupMixin
 from django.utils.datastructures import OrderedSet
+from django.utils.deprecation import RemovedInDjango40Warning
 from django.utils.functional import cached_property
 
 
@@ -463,6 +465,17 @@ class IsNull(BuiltinLookup):
     prepare_rhs = False
 
     def as_sql(self, compiler, connection):
+        if not isinstance(self.rhs, bool):
+            # When the deprecation ends, replace with:
+            # raise ValueError(
+            #     'The QuerySet value for an isnull lookup must be True or '
+            #     'False.'
+            # )
+            warnings.warn(
+                'Using a non-boolean value for an isnull lookup is '
+                'deprecated, use True or False instead.',
+                RemovedInDjango40Warning,
+            )
         sql, params = compiler.compile(self.lhs)
         if self.rhs:
             return "%s IS NULL" % sql, params

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11905.py b/tests/test_repro_agent_django__django-11905.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11905.py
@@ -0,0 +1,25 @@
+from django.db import connection, models
+from django.test import TransactionTestCase
+
+
+class LookupTests(TransactionTestCase):
+    available_apps = []
+
+    def test_isnull_lookup_rejects_non_boolean_rhs(self):
+        class IsNullModel(models.Model):
+            nullable_text = models.TextField(null=True)
+
+            class Meta:
+                app_label = 'repro_agent'
+
+        with connection.schema_editor() as editor:
+            editor.create_model(IsNullModel)
+        try:
+            IsNullModel.objects.create(nullable_text=None)
+
+            msg = 'The QuerySet value for an isnull lookup must be True or False.'
+            with self.assertRaisesMessage(ValueError, msg):
+                list(IsNullModel.objects.filter(nullable_text__isnull='false'))
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(IsNullModel)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/lookups\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11905
cat coverage.cover
git checkout 2f72480fbd27896c986c45193e1603e35c0b19a7
git apply /root/pre_state.patch
