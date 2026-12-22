#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 191f6a9a4586b5e5f79f4f42f190e7ad4bbacc84 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 191f6a9a4586b5e5f79f4f42f190e7ad4bbacc84
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/admin/checks.py b/django/contrib/admin/checks.py
--- a/django/contrib/admin/checks.py
+++ b/django/contrib/admin/checks.py
@@ -916,9 +916,10 @@ def _check_list_display_item(self, obj, item, label):
                         id="admin.E108",
                     )
                 ]
-        if isinstance(field, models.ManyToManyField) or (
-            getattr(field, "rel", None) and field.rel.field.many_to_one
-        ):
+        if (
+            getattr(field, "is_relation", False)
+            and (field.many_to_many or field.one_to_many)
+        ) or (getattr(field, "rel", None) and field.rel.field.many_to_one):
             return [
                 checks.Error(
                     f"The value of '{label}' must not be a many-to-many field or a "

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16816.py b/tests/test_repro_agent_django__django-16816.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16816.py
@@ -0,0 +1,43 @@
+from django.contrib import admin
+from django.contrib.admin.sites import AdminSite
+from django.core.checks import Error
+from django.db import models
+from django.test import SimpleTestCase
+from django.test.utils import isolate_apps
+
+
+class ListDisplayRegressionTests(SimpleTestCase):
+    @isolate_apps()
+    def test_list_display_reverse_many_to_many_choice_raises_e109(self):
+        class Question(models.Model):
+            question = models.CharField(max_length=200)
+
+            class Meta:
+                app_label = "repro_admin_check"
+
+        class Choice(models.Model):
+            # Reverse accessor on Question is "choice".
+            questions = models.ManyToManyField(
+                Question,
+                related_name="choice",
+            )
+
+            class Meta:
+                app_label = "repro_admin_check"
+
+        class QuestionAdmin(admin.ModelAdmin):
+            list_display = ("choice",)
+
+        errors = QuestionAdmin(Question, AdminSite()).check()
+
+        self.assertEqual(
+            errors,
+            [
+                Error(
+                    "The value of 'list_display[0]' must not be a many-to-many "
+                    "field or a reverse foreign key.",
+                    obj=QuestionAdmin,
+                    id="admin.E109",
+                )
+            ],
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/admin/checks\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16816
cat coverage.cover
git checkout 191f6a9a4586b5e5f79f4f42f190e7ad4bbacc84
git apply /root/pre_state.patch
