#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4142739af1cda53581af4169dbe16d6cd5e26948 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4142739af1cda53581af4169dbe16d6cd5e26948
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/sql/query.py b/django/db/models/sql/query.py
--- a/django/db/models/sql/query.py
+++ b/django/db/models/sql/query.py
@@ -779,7 +779,13 @@ def _get_only_select_mask(self, opts, mask, select_mask=None):
         # Only include fields mentioned in the mask.
         for field_name, field_mask in mask.items():
             field = opts.get_field(field_name)
-            field_select_mask = select_mask.setdefault(field, {})
+            # Retrieve the actual field associated with reverse relationships
+            # as that's what is expected in the select mask.
+            if field in opts.related_objects:
+                field_key = field.field
+            else:
+                field_key = field
+            field_select_mask = select_mask.setdefault(field_key, {})
             if field_mask:
                 if not field.is_relation:
                     raise FieldError(next(iter(field_mask)))

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16910.py b/tests/test_repro_agent_django__django-16910.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16910.py
@@ -0,0 +1,74 @@
+import sys
+import tempfile
+import textwrap
+from pathlib import Path
+
+from django.test import SimpleTestCase
+from django.test.utils import isolate_apps
+
+
+class ReverseOneToOneOnlySelectRelatedTests(SimpleTestCase):
+    def test_only_with_select_related_on_reverse_onetoone(self):
+        with tempfile.TemporaryDirectory() as tmpdir:
+            tmp_path = Path(tmpdir)
+            app_dir = tmp_path / "repro_django_16910"
+            app_dir.mkdir()
+            (app_dir / "__init__.py").write_text("", encoding="utf-8")
+            (app_dir / "apps.py").write_text(
+                textwrap.dedent(
+                    """
+                    from django.apps import AppConfig
+
+
+                    class ReproDjango16910Config(AppConfig):
+                        name = "repro_django_16910"
+                    """
+                ),
+                encoding="utf-8",
+            )
+
+            sys.path.insert(0, tmpdir)
+            try:
+                with isolate_apps("repro_django_16910.apps.ReproDjango16910Config"):
+                    from django.db import models
+
+                    class Main(models.Model):
+                        main_field_1 = models.CharField(blank=True, max_length=45)
+                        main_field_2 = models.CharField(blank=True, max_length=45)
+                        main_field_3 = models.CharField(blank=True, max_length=45)
+
+                        class Meta:
+                            app_label = "repro_django_16910"
+
+                    class Secondary(models.Model):
+                        main = models.OneToOneField(
+                            Main,
+                            primary_key=True,
+                            related_name="secondary",
+                            on_delete=models.CASCADE,
+                        )
+                        secondary_field_1 = models.CharField(blank=True, max_length=45)
+                        secondary_field_2 = models.CharField(blank=True, max_length=45)
+                        secondary_field_3 = models.CharField(blank=True, max_length=45)
+
+                        class Meta:
+                            app_label = "repro_django_16910"
+
+                    qs = Main.objects.select_related("secondary").only(
+                        "main_field_1",
+                        "secondary__secondary_field_1",
+                    )
+                    sql = str(qs.query)
+
+                    self.assertIn(f'"{Main._meta.db_table}"."main_field_1"', sql)
+                    self.assertIn(
+                        f'"{Secondary._meta.db_table}"."secondary_field_1"', sql
+                    )
+                    self.assertNotIn(
+                        f'"{Secondary._meta.db_table}"."secondary_field_2"', sql
+                    )
+                    self.assertNotIn(
+                        f'"{Secondary._meta.db_table}"."secondary_field_3"', sql
+                    )
+            finally:
+                sys.path.remove(tmpdir)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/sql/query\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16910
cat coverage.cover
git checkout 4142739af1cda53581af4169dbe16d6cd5e26948
git apply /root/pre_state.patch
