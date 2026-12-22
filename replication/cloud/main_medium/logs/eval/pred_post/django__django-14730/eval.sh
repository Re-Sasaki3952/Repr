#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4fe3774c729f3fd5105b3001fe69a70bdca95ac3 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4fe3774c729f3fd5105b3001fe69a70bdca95ac3
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/fields/related.py b/django/db/models/fields/related.py
--- a/django/db/models/fields/related.py
+++ b/django/db/models/fields/related.py
@@ -1258,6 +1258,16 @@ def _check_ignored_options(self, **kwargs):
                 )
             )
 
+        if self.remote_field.symmetrical and self._related_name:
+            warnings.append(
+                checks.Warning(
+                    'related_name has no effect on ManyToManyField '
+                    'with a symmetrical relationship, e.g. to "self".',
+                    obj=self,
+                    id='fields.W345',
+                )
+            )
+
         return warnings
 
     def _check_relationship_model(self, from_model=None, **kwargs):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-14730.py b/tests/test_repro_agent_django__django-14730.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-14730.py
@@ -0,0 +1,30 @@
+from django.core.checks import Error
+from django.db import models
+from django.test.testcases import SimpleTestCase
+from django.test.utils import isolate_apps
+
+
+@isolate_apps("invalid_models_tests")
+class SymmetricalManyToManyRelatedNameTests(SimpleTestCase):
+
+    def test_related_name_on_symmetrical_self_many_to_many_field(self):
+        class Model(models.Model):
+            m2m = models.ManyToManyField(
+                "self",
+                symmetrical=True,
+                related_name="friends",
+            )
+
+            class Meta:
+                app_label = "invalid_models_tests"
+
+        errors = Model.check()
+        self.assertEqual(len(errors), 1)
+
+        error = errors[0]
+        self.assertIsInstance(error, Error)
+        self.assertIs(error.obj, Model._meta.get_field("m2m"))
+
+        error_text = f"{error.msg} {error.hint or ''}".lower()
+        self.assertIn("related_name", error_text)
+        self.assertIn("symmetrical", error_text)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/fields/related\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-14730
cat coverage.cover
git checkout 4fe3774c729f3fd5105b3001fe69a70bdca95ac3
git apply /root/pre_state.patch
