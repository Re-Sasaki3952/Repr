#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b64db05b9cedd96905d637a2d824cbbf428e40e7 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b64db05b9cedd96905d637a2d824cbbf428e40e7
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/contrib/admin/views/autocomplete.py b/django/contrib/admin/views/autocomplete.py
--- a/django/contrib/admin/views/autocomplete.py
+++ b/django/contrib/admin/views/autocomplete.py
@@ -11,7 +11,8 @@ class AutocompleteJsonView(BaseListView):
 
     def get(self, request, *args, **kwargs):
         """
-        Return a JsonResponse with search results of the form:
+        Return a JsonResponse with search results as defined in
+        serialize_result(), by default:
         {
             results: [{id: "123" text: "foo"}],
             pagination: {more: true}
@@ -26,12 +27,19 @@ def get(self, request, *args, **kwargs):
         context = self.get_context_data()
         return JsonResponse({
             'results': [
-                {'id': str(getattr(obj, to_field_name)), 'text': str(obj)}
+                self.serialize_result(obj, to_field_name)
                 for obj in context['object_list']
             ],
             'pagination': {'more': context['page_obj'].has_next()},
         })
 
+    def serialize_result(self, obj, to_field_name):
+        """
+        Convert the provided model object to a dictionary that is added to the
+        results list.
+        """
+        return {'id': str(getattr(obj, to_field_name)), 'text': str(obj)}
+
     def get_paginator(self, *args, **kwargs):
         """Use the ModelAdmin's paginator."""
         return self.model_admin.get_paginator(self.request, *args, **kwargs)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14752.py b/tests/test_repro_agent_django__django-14752.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14752.py
@@ -0,0 +1,88 @@
+import json
+
+from django.contrib import admin
+from django.contrib.admin.views.autocomplete import AutocompleteJsonView
+from django.contrib.auth.models import User
+from django.db import models
+from django.test import RequestFactory, TestCase
+
+
+class ReproQuestion(models.Model):
+    question = models.CharField(max_length=20)
+
+    class Meta:
+        app_label = 'auth'
+        ordering = ['question']
+
+    def __str__(self):
+        return self.question
+
+
+class ReproAnswer(models.Model):
+    question = models.ForeignKey(ReproQuestion, models.PROTECT)
+
+    class Meta:
+        app_label = 'auth'
+
+
+class ReproQuestionAdmin(admin.ModelAdmin):
+    search_fields = ['question']
+
+
+class ReproAnswerAdmin(admin.ModelAdmin):
+    autocomplete_fields = ['question']
+
+
+site = admin.AdminSite(name='autocomplete_admin_repro')
+site.register(ReproQuestion, ReproQuestionAdmin)
+site.register(ReproAnswer, ReproAnswerAdmin)
+
+
+class AutocompleteJsonViewSerializeResultTests(TestCase):
+    factory = RequestFactory()
+
+    @classmethod
+    def setUpTestData(cls):
+        cls.superuser = User.objects.create_superuser(
+            username='superuser',
+            email='superuser@example.com',
+            password='password',
+        )
+
+    def test_serialize_result_can_add_extra_fields(self):
+        question = ReproQuestion.objects.create(question='What is your question?')
+
+        class CustomAutocompleteJsonView(AutocompleteJsonView):
+            def serialize_result(self, obj, to_field_name):
+                return {
+                    **super().serialize_result(obj, to_field_name),
+                    'notes': obj.question,
+                }
+
+        request = self.factory.get(
+            '/admin/autocomplete/',
+            {
+                'term': 'question',
+                'app_label': ReproAnswer._meta.app_label,
+                'model_name': ReproAnswer._meta.model_name,
+                'field_name': 'question',
+            },
+        )
+        request.user = self.superuser
+
+        response = CustomAutocompleteJsonView.as_view(admin_site=site)(request)
+
+        self.assertEqual(response.status_code, 200)
+        self.assertEqual(
+            json.loads(response.content.decode('utf-8')),
+            {
+                'results': [
+                    {
+                        'id': str(question.pk),
+                        'text': str(question),
+                        'notes': question.question,
+                    }
+                ],
+                'pagination': {'more': False},
+            },
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/admin/views/autocomplete\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14752
cat coverage.cover
git checkout b64db05b9cedd96905d637a2d824cbbf428e40e7
git apply /root/pre_state.patch
