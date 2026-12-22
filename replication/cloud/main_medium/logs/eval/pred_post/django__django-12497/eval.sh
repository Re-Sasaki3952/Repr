#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD a4881f5e5d7ee38b7e83301331a0b4962845ef8a >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff a4881f5e5d7ee38b7e83301331a0b4962845ef8a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/fields/related.py b/django/db/models/fields/related.py
--- a/django/db/models/fields/related.py
+++ b/django/db/models/fields/related.py
@@ -1309,7 +1309,7 @@ def _check_relationship_model(self, from_model=None, **kwargs):
                              "through_fields keyword argument.") % (self, from_model_name),
                             hint=(
                                 'If you want to create a recursive relationship, '
-                                'use ForeignKey("%s", symmetrical=False, through="%s").'
+                                'use ManyToManyField("%s", through="%s").'
                             ) % (
                                 RECURSIVE_RELATIONSHIP_CONSTANT,
                                 relationship_model_name,
@@ -1329,7 +1329,7 @@ def _check_relationship_model(self, from_model=None, **kwargs):
                             "through_fields keyword argument." % (self, to_model_name),
                             hint=(
                                 'If you want to create a recursive relationship, '
-                                'use ForeignKey("%s", symmetrical=False, through="%s").'
+                                'use ManyToManyField("%s", through="%s").'
                             ) % (
                                 RECURSIVE_RELATIONSHIP_CONSTANT,
                                 relationship_model_name,

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12497.py b/tests/test_repro_agent_django__django-12497.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12497.py
@@ -0,0 +1,55 @@
+from django.core.checks import Error
+from django.db import models
+from django.test.testcases import SimpleTestCase
+from django.test.utils import isolate_apps
+
+
+@isolate_apps('invalid_models_tests')
+class RelativeFieldTests(SimpleTestCase):
+    def test_ambiguous_relationship_model(self):
+        class Person(models.Model):
+            class Meta:
+                app_label = 'invalid_models_tests'
+
+        class Group(models.Model):
+            field = models.ManyToManyField(
+                'Person',
+                through='AmbiguousRelationship',
+                related_name='tertiary',
+            )
+
+            class Meta:
+                app_label = 'invalid_models_tests'
+
+        class AmbiguousRelationship(models.Model):
+            first_person = models.ForeignKey(
+                Person,
+                models.CASCADE,
+                related_name='first',
+            )
+            second_person = models.ForeignKey(
+                Person,
+                models.CASCADE,
+                related_name='second',
+            )
+            second_model = models.ForeignKey(Group, models.CASCADE)
+
+            class Meta:
+                app_label = 'invalid_models_tests'
+
+        field = Group._meta.get_field('field')
+        self.assertEqual(field.check(from_model=Group), [
+            Error(
+                "The model is used as an intermediate model by "
+                "'invalid_models_tests.Group.field', but it has more than one "
+                "foreign key to 'Person', which is ambiguous. You must specify "
+                "which foreign key Django should use via the through_fields "
+                "keyword argument.",
+                hint=(
+                    'If you want to create a recursive relationship, use '
+                    'ManyToManyField("self", through="AmbiguousRelationship").'
+                ),
+                obj=field,
+                id='fields.E335',
+            ),
+        ])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/fields/related\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12497
cat coverage.cover
git checkout a4881f5e5d7ee38b7e83301331a0b4962845ef8a
git apply /root/pre_state.patch
