#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 49ae7ce50a874f8a04cd910882fb9571ff3a0d7a >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 49ae7ce50a874f8a04cd910882fb9571ff3a0d7a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/query.py b/django/db/models/query.py
--- a/django/db/models/query.py
+++ b/django/db/models/query.py
@@ -1138,6 +1138,7 @@ def distinct(self, *field_names):
         """
         Return a new QuerySet instance that will select only distinct results.
         """
+        self._not_support_combined_queries('distinct')
         assert not self.query.is_sliced, \
             "Cannot create distinct fields once a slice has been taken."
         obj = self._chain()

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12908.py b/tests/test_repro_agent_django__django-12908.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12908.py
@@ -0,0 +1,24 @@
+from django.db import NotSupportedError, models
+from django.db.models import IntegerField, Value
+from django.test import TestCase
+
+
+class UnionDistinctTests(TestCase):
+    def test_distinct_after_union_raises_not_supported(self):
+        class Sample(models.Model):
+            name = models.CharField(max_length=20)
+
+            class Meta:
+                app_label = 'test_repro_agent_django_12908'
+
+        qs1 = Sample.objects.filter(name='a').annotate(
+            rank=Value(0, IntegerField())
+        )
+        qs2 = Sample.objects.filter(name='b').annotate(
+            rank=Value(1, IntegerField())
+        )
+
+        qs = qs1.union(qs2).order_by('name')
+        msg = 'Calling QuerySet.distinct() after union() is not supported.'
+        with self.assertRaisesMessage(NotSupportedError, msg):
+            qs.distinct('name')

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/query\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12908
cat coverage.cover
git checkout 49ae7ce50a874f8a04cd910882fb9571ff3a0d7a
git apply /root/pre_state.patch
