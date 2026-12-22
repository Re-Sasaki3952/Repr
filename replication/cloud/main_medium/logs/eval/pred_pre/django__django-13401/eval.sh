#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 453967477e3ddae704cd739eac2449c0e13d464c >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 453967477e3ddae704cd739eac2449c0e13d464c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13401.py b/tests/test_repro_agent_django__django-13401.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13401.py
@@ -0,0 +1,30 @@
+from django.db import models
+from django.test import SimpleTestCase
+from django.test.utils import isolate_apps
+
+
+class AbstractFieldEqualityTests(SimpleTestCase):
+    @isolate_apps()
+    def test_abstract_model_fields_from_different_subclasses_are_not_equal(self):
+        class A(models.Model):
+            myfield = models.IntegerField()
+
+            class Meta:
+                abstract = True
+                app_label = "repro"
+
+        class B(A):
+            class Meta:
+                app_label = "repro"
+
+        class C(A):
+            class Meta:
+                app_label = "repro"
+
+        field_b = B._meta.get_field("myfield")
+        field_c = C._meta.get_field("myfield")
+
+        self.assertIs(field_b.model, B)
+        self.assertIs(field_c.model, C)
+        self.assertNotEqual(field_b, field_c)
+        self.assertEqual(len({field_b, field_c}), 2)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/fields/__init__\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13401
cat coverage.cover
git checkout 453967477e3ddae704cd739eac2449c0e13d464c
git apply /root/pre_state.patch
