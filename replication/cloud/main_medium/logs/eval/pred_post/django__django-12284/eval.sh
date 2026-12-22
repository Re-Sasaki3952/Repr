#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD c5e373d48cbdd923575956fed477b63d66d9603f >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff c5e373d48cbdd923575956fed477b63d66d9603f
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/fields/__init__.py b/django/db/models/fields/__init__.py
--- a/django/db/models/fields/__init__.py
+++ b/django/db/models/fields/__init__.py
@@ -764,7 +764,11 @@ def contribute_to_class(self, cls, name, private_only=False):
             if not getattr(cls, self.attname, None):
                 setattr(cls, self.attname, self.descriptor_class(self))
         if self.choices is not None:
-            if not hasattr(cls, 'get_%s_display' % self.name):
+            # Don't override a get_FOO_display() method defined explicitly on
+            # this class, but don't check methods derived from inheritance, to
+            # allow overriding inherited choices. For more complex inheritance
+            # structures users should override contribute_to_class().
+            if 'get_%s_display' % self.name not in cls.__dict__:
                 setattr(
                     cls,
                     'get_%s_display' % self.name,

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12284.py b/tests/test_repro_agent_django__django-12284.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12284.py
@@ -0,0 +1,30 @@
+from django.db import models
+from django.test import SimpleTestCase
+from django.test.utils import isolate_apps
+
+
+@isolate_apps()
+class InheritedChoicesDisplayTests(SimpleTestCase):
+    def test_get_field_display_uses_child_choices(self):
+        base_choices = [
+            ("A", "output1"),
+            ("B", "output2"),
+        ]
+        child_choices = base_choices + [
+            ("C", "output3"),
+        ]
+
+        class AbstractBase(models.Model):
+            field_foo = models.CharField(max_length=254, choices=base_choices)
+
+            class Meta:
+                abstract = True
+                app_label = "repro"
+
+        class Child(AbstractBase):
+            field_foo = models.CharField(max_length=254, choices=child_choices)
+
+            class Meta:
+                app_label = "repro"
+
+        self.assertEqual(Child(field_foo="C").get_field_foo_display(), "output3")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/fields/__init__\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12284
cat coverage.cover
git checkout c5e373d48cbdd923575956fed477b63d66d9603f
git apply /root/pre_state.patch
