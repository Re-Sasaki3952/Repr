#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 03cadb912c78b769d6bf4a943a2a35fc1d952960 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 03cadb912c78b769d6bf4a943a2a35fc1d952960
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/fields/__init__.py b/django/db/models/fields/__init__.py
--- a/django/db/models/fields/__init__.py
+++ b/django/db/models/fields/__init__.py
@@ -994,6 +994,15 @@ def formfield(self, **kwargs):
             defaults = {'form_class': form_class, 'required': False}
         return super().formfield(**{**defaults, **kwargs})
 
+    def select_format(self, compiler, sql, params):
+        sql, params = super().select_format(compiler, sql, params)
+        # Filters that match everything are handled as empty strings in the
+        # WHERE clause, but in SELECT or GROUP BY list they must use a
+        # predicate that's always True.
+        if sql == '':
+            sql = '1'
+        return sql, params
+
 
 class CharField(Field):
     description = _("String (up to %(max_length)s)")

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15213.py b/tests/test_repro_agent_django__django-15213.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15213.py
@@ -0,0 +1,17 @@
+from django.contrib.contenttypes.models import ContentType
+from django.db.models import BooleanField, ExpressionWrapper, Q
+from django.test import TestCase, skipUnlessDBFeature
+
+
+class ExpressionWrapperNegatedEmptyQTests(TestCase):
+    @classmethod
+    def setUpTestData(cls):
+        ContentType.objects.create(app_label='repro_app', model='repromodel')
+
+    @skipUnlessDBFeature('supports_boolean_expr_in_select_clause')
+    def test_expressionwrapper_negated_empty_q_in_select_clause(self):
+        qs = ContentType.objects.annotate(
+            foo=ExpressionWrapper(~Q(pk__in=[]), output_field=BooleanField()),
+        ).order_by('pk').values_list('foo', flat=True)
+
+        self.assertSequenceEqual(list(qs), [True] * ContentType.objects.count())

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/fields/__init__\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15213
cat coverage.cover
git checkout 03cadb912c78b769d6bf4a943a2a35fc1d952960
git apply /root/pre_state.patch
