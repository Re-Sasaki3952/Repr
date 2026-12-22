#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 89d41cba392b759732ba9f1db4ff29ed47da6a56 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 89d41cba392b759732ba9f1db4ff29ed47da6a56
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/serializer.py b/django/db/migrations/serializer.py
--- a/django/db/migrations/serializer.py
+++ b/django/db/migrations/serializer.py
@@ -269,7 +269,7 @@ def serialize(self):
             if module == builtins.__name__:
                 return self.value.__name__, set()
             else:
-                return "%s.%s" % (module, self.value.__name__), {"import %s" % module}
+                return "%s.%s" % (module, self.value.__qualname__), {"import %s" % module}
 
 
 class UUIDSerializer(BaseSerializer):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12125.py b/tests/test_repro_agent_django__django-12125.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12125.py
@@ -0,0 +1,21 @@
+from django.db import models
+from django.db.migrations.writer import MigrationWriter
+from django.test import SimpleTestCase
+
+
+class Outer:
+    class Inner:
+        pass
+
+
+class WriterTests(SimpleTestCase):
+    def test_serialize_nested_class_reference(self):
+        field = models.IntegerField(default=Outer.Inner)
+        expected = (
+            f"models.IntegerField(default={Outer.Inner.__module__}.Outer.Inner)",
+            {
+                "from django.db import models",
+                f"import {Outer.Inner.__module__}",
+            },
+        )
+        self.assertEqual(MigrationWriter.serialize(field), expected)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/serializer\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12125
cat coverage.cover
git checkout 89d41cba392b759732ba9f1db4ff29ed47da6a56
git apply /root/pre_state.patch
