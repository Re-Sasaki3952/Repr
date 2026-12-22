#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 36bc47069ce071e80c8129500de3b8664d2058a7 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 36bc47069ce071e80c8129500de3b8664d2058a7
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/forms/models.py b/django/forms/models.py
--- a/django/forms/models.py
+++ b/django/forms/models.py
@@ -97,10 +97,18 @@ def model_to_dict(instance, fields=None, exclude=None):
 
 def apply_limit_choices_to_to_formfield(formfield):
     """Apply limit_choices_to to the formfield's queryset if needed."""
+    from django.db.models import Exists, OuterRef, Q
     if hasattr(formfield, 'queryset') and hasattr(formfield, 'get_limit_choices_to'):
         limit_choices_to = formfield.get_limit_choices_to()
-        if limit_choices_to is not None:
-            formfield.queryset = formfield.queryset.complex_filter(limit_choices_to)
+        if limit_choices_to:
+            complex_filter = limit_choices_to
+            if not isinstance(complex_filter, Q):
+                complex_filter = Q(**limit_choices_to)
+            complex_filter &= Q(pk=OuterRef('pk'))
+            # Use Exists() to avoid potential duplicates.
+            formfield.queryset = formfield.queryset.filter(
+                Exists(formfield.queryset.model._base_manager.filter(complex_filter)),
+            )
 
 
 def fields_for_model(model, fields=None, exclude=None, widgets=None,

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13315.py b/tests/test_repro_agent_django__django-13315.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13315.py
@@ -0,0 +1,86 @@
+from django.contrib import admin
+from django.contrib.auth.models import Group
+from django.db import connection, models
+from django.test import RequestFactory, TransactionTestCase
+
+from django.contrib.auth import get_user_model
+
+
+admin_site = admin.AdminSite(name="testadmin")
+
+
+class ForeignKeyLimitChoicesToRegressionTest(TransactionTestCase):
+    # The custom test runner in this repository requires TransactionTestCase
+    # subclasses to declare available_apps explicitly.
+    available_apps = [
+        "django.contrib.admin",
+        "django.contrib.auth",
+        "django.contrib.contenttypes",
+        "django.contrib.sessions",
+        "django.contrib.messages",
+        "django.contrib.sites",
+        "django.contrib.staticfiles",
+    ]
+
+    def setUp(self):
+        super().setUp()
+        User = get_user_model()
+        self.superuser = User.objects.create_superuser(
+            username="superuser",
+            email="superuser@example.com",
+            password="password",
+        )
+
+    def test_foreign_key_limit_choices_to_join_queryset_is_deduplicated_in_admin_form(self):
+        User = get_user_model()
+
+        class Source(models.Model):
+            user = models.ForeignKey(
+                User,
+                on_delete=models.CASCADE,
+                limit_choices_to=models.Q(groups__name__startswith="match"),
+            )
+
+            class Meta:
+                app_label = "repro"
+
+        class SourceAdmin(admin.ModelAdmin):
+            pass
+
+        with connection.schema_editor() as editor:
+            editor.create_model(Source)
+
+        try:
+            allowed = User.objects.create_user(
+                username="allowed",
+                email="allowed@example.com",
+                password="password",
+            )
+            filtered = User.objects.create_user(
+                username="filtered",
+                email="filtered@example.com",
+                password="password",
+            )
+
+            # Two matching groups create two join rows for the same user.
+            match_one = Group.objects.create(name="match-one")
+            match_two = Group.objects.create(name="match-two")
+            allowed.groups.add(match_one, match_two)
+
+            # This user shouldn't match the limit_choices_to filter.
+            Group.objects.create(name="other")
+            filtered.groups.clear()
+
+            request = RequestFactory().get("/")
+            request.user = self.superuser
+
+            form = SourceAdmin(Source, admin_site).get_form(request)()
+            html = str(form["user"])
+
+            # Correct behavior: the matching user is rendered once, even though
+            # the join-based Q() matches it through multiple related rows.
+            self.assertEqual(html.count(f">{allowed.username}</option>"), 1)
+            self.assertNotIn(f">{filtered.username}</option>", html)
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(Source)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/forms/models\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13315
cat coverage.cover
git checkout 36bc47069ce071e80c8129500de3b8664d2058a7
git apply /root/pre_state.patch
