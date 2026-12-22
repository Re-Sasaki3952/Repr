#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4a72da71001f154ea60906a2f74898d32b7322a7 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4a72da71001f154ea60906a2f74898d32b7322a7
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/serializer.py b/django/db/migrations/serializer.py
--- a/django/db/migrations/serializer.py
+++ b/django/db/migrations/serializer.py
@@ -168,7 +168,7 @@ def serialize(self):
         ):
             klass = self.value.__self__
             module = klass.__module__
-            return "%s.%s.%s" % (module, klass.__name__, self.value.__name__), {
+            return "%s.%s.%s" % (module, klass.__qualname__, self.value.__name__), {
                 "import %s" % module
             }
         # Further error checking

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-17087.py b/tests/test_repro_agent_django__django-17087.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-17087.py
@@ -0,0 +1,29 @@
+from django.db import models
+from django.db.migrations.writer import MigrationWriter
+from django.test import SimpleTestCase
+
+
+class Profile:
+    class Capability(models.TextChoices):
+        BASIC = "BASIC", "Basic"
+        PROFESSIONAL = "PROFESSIONAL", "Professional"
+
+        @classmethod
+        def default(cls):
+            return cls.BASIC
+
+
+class NestedClassMethodDefaultTests(SimpleTestCase):
+    def test_nested_classmethod_default_serializes_full_qualname(self):
+        field = models.CharField(max_length=30, default=Profile.Capability.default)
+
+        serialized, imports = MigrationWriter.serialize(field)
+
+        self.assertEqual(
+            serialized,
+            f"models.CharField(default={Profile.Capability.__module__}.Profile.Capability.default, max_length=30)",
+        )
+        self.assertEqual(
+            imports,
+            {"from django.db import models", f"import {Profile.Capability.__module__}"},
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/serializer\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-17087
cat coverage.cover
git checkout 4a72da71001f154ea60906a2f74898d32b7322a7
git apply /root/pre_state.patch
