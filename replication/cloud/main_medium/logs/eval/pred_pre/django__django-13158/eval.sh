#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7af8f4127397279d19ef7c7899e93018274e2f9b >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7af8f4127397279d19ef7c7899e93018274e2f9b
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13158.py b/tests/test_repro_agent_django__django-13158.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13158.py
@@ -0,0 +1,37 @@
+from django import forms
+from django.db import connection, models
+from django.test import TransactionTestCase, skipUnlessDBFeature
+
+
+class CombinedQuerysetNoneTests(TransactionTestCase):
+    available_apps = []
+
+    @skipUnlessDBFeature("supports_select_union")
+    def test_model_multiple_choice_field_empty_combined_queryset_is_empty(self):
+        class Publication(models.Model):
+            title = models.CharField(max_length=30)
+
+            class Meta:
+                app_label = "test_repro_agent_django_13158"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(Publication)
+        try:
+            Publication.objects.create(id=1, title="low")
+            Publication.objects.create(id=2, title="middle")
+            Publication.objects.create(id=6, title="high")
+
+            class PublicationForm(forms.Form):
+                publications = forms.ModelMultipleChoiceField(
+                    queryset=Publication.objects.filter(id__lt=2).union(
+                        Publication.objects.filter(id__gt=5),
+                    ),
+                    required=False,
+                )
+
+            form = PublicationForm(data={"publications": []})
+            self.assertTrue(form.is_valid())
+            self.assertEqual(list(form.cleaned_data["publications"]), [])
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(Publication)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/query\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13158
cat coverage.cover
git checkout 7af8f4127397279d19ef7c7899e93018274e2f9b
git apply /root/pre_state.patch
