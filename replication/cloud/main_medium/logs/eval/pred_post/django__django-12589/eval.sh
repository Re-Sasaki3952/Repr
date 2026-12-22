#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 895f28f9cbed817c00ab68770433170d83132d90 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 895f28f9cbed817c00ab68770433170d83132d90
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/query.py b/django/db/models/sql/query.py
--- a/django/db/models/sql/query.py
+++ b/django/db/models/sql/query.py
@@ -1927,6 +1927,19 @@ def set_group_by(self, allow_aliases=True):
         primary key, and the query would be equivalent, the optimization
         will be made automatically.
         """
+        # Column names from JOINs to check collisions with aliases.
+        if allow_aliases:
+            column_names = set()
+            seen_models = set()
+            for join in list(self.alias_map.values())[1:]:  # Skip base table.
+                model = join.join_field.related_model
+                if model not in seen_models:
+                    column_names.update({
+                        field.column
+                        for field in model._meta.local_concrete_fields
+                    })
+                    seen_models.add(model)
+
         group_by = list(self.select)
         if self.annotation_select:
             for alias, annotation in self.annotation_select.items():
@@ -1940,7 +1953,7 @@ def set_group_by(self, allow_aliases=True):
                     warnings.warn(msg, category=RemovedInDjango40Warning)
                     group_by_cols = annotation.get_group_by_cols()
                 else:
-                    if not allow_aliases:
+                    if not allow_aliases or alias in column_names:
                         alias = None
                     group_by_cols = annotation.get_group_by_cols(alias=alias)
                 group_by.extend(group_by_cols)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12589.py b/tests/test_repro_agent_django__django-12589.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12589.py
@@ -0,0 +1,99 @@
+"""
+Regression test for Django ticket #12589.
+
+The bug is that a Subquery annotation named "status" can be rendered in GROUP BY
+as the bare alias ("status") instead of as the full subquery expression.
+"""
+
+from django.db import connection, models
+from django.db.models import Count, OuterRef, Q, Subquery
+from django.test import TransactionTestCase, skipUnlessDBFeature
+from django.test.utils import isolate_apps
+
+
+class SubqueryGroupByRegressionTests(TransactionTestCase):
+    available_apps = []
+
+    @skipUnlessDBFeature("supports_subqueries_in_group_by")
+    @isolate_apps()
+    def test_subquery_annotation_groups_by_full_expression(self):
+        class A(models.Model):
+            bs = models.ManyToManyField(
+                "B",
+                related_name="a",
+                through="AB",
+            )
+
+            class Meta:
+                app_label = "groupby_regression_12589"
+
+        class B(models.Model):
+            class Meta:
+                app_label = "groupby_regression_12589"
+
+        class AB(models.Model):
+            a = models.ForeignKey(
+                A,
+                on_delete=models.CASCADE,
+                related_name="ab_a",
+            )
+            b = models.ForeignKey(
+                B,
+                on_delete=models.CASCADE,
+                related_name="ab_b",
+            )
+            status = models.IntegerField()
+
+            class Meta:
+                app_label = "groupby_regression_12589"
+
+        class C(models.Model):
+            a = models.ForeignKey(
+                A,
+                null=True,
+                blank=True,
+                on_delete=models.SET_NULL,
+                related_name="c",
+            )
+            status = models.IntegerField()
+
+            class Meta:
+                app_label = "groupby_regression_12589"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(B)
+            editor.create_model(A)
+            editor.create_model(AB)
+            editor.create_model(C)
+
+        try:
+            a = A.objects.create()
+            b = B.objects.create()
+            AB.objects.create(a=a, b=b, status=7)
+            C.objects.create(a=a, status=11)
+
+            ab_query = AB.objects.filter(a=OuterRef("pk"), b=b.pk)
+            filter_conditions = Q(pk=a.pk) | Q(bs=b.pk)
+
+            qs = (
+                A.objects.filter(filter_conditions)
+                .annotate(
+                    status=Subquery(ab_query.values("status")),
+                    c_count=Count("bs"),
+                )
+                .values("status")
+                .annotate(total_count=Count("status"))
+            )
+
+            sql = " ".join(str(qs.query).split())
+
+            # Fixed behavior: GROUP BY must use the full subquery expression,
+            # not the bare annotation alias.
+            self.assertNotIn('GROUP BY "status"', sql)
+            self.assertIn("GROUP BY (SELECT", sql)
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(C)
+                editor.delete_model(AB)
+                editor.delete_model(A)
+                editor.delete_model(B)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/query\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12589
cat coverage.cover
git checkout 895f28f9cbed817c00ab68770433170d83132d90
git apply /root/pre_state.patch
