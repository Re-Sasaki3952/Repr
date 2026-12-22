#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 8328811f048fed0dd22573224def8c65410c9f2e >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 8328811f048fed0dd22573224def8c65410c9f2e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/base.py b/django/db/models/base.py
--- a/django/db/models/base.py
+++ b/django/db/models/base.py
@@ -1926,6 +1926,12 @@ def _check_constraints(cls, databases):
                         id='models.W038',
                     )
                 )
+            fields = (
+                field
+                for constraint in cls._meta.constraints if isinstance(constraint, UniqueConstraint)
+                for field in constraint.fields
+            )
+            errors.extend(cls._check_local_fields(fields, 'constraints'))
         return errors
 
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12856.py b/tests/test_repro_agent_django__django-12856.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12856.py
@@ -0,0 +1,29 @@
+from django.core.checks import Error
+from django.db import models
+from django.test import SimpleTestCase
+from django.test.utils import isolate_apps
+
+
+@isolate_apps("invalid_models_tests")
+class UniqueConstraintFieldChecksTests(SimpleTestCase):
+    def test_unique_constraint_pointing_to_missing_field(self):
+        class Model(models.Model):
+            class Meta:
+                app_label = "invalid_models_tests"
+                constraints = [
+                    models.UniqueConstraint(
+                        fields=["missing_field"],
+                        name="uniq_missing_field",
+                    ),
+                ]
+
+        self.assertEqual(
+            Model.check(),
+            [
+                Error(
+                    "'constraints' refers to the nonexistent field 'missing_field'.",
+                    obj=Model,
+                    id="models.E012",
+                ),
+            ],
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/base\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12856
cat coverage.cover
git checkout 8328811f048fed0dd22573224def8c65410c9f2e
git apply /root/pre_state.patch
