#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD b30c0081d4d8a31ab7dc7f72a4c7099af606ef29 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff b30c0081d4d8a31ab7dc7f72a4c7099af606ef29
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/migrations/serializer.py b/django/db/migrations/serializer.py
--- a/django/db/migrations/serializer.py
+++ b/django/db/migrations/serializer.py
@@ -16,7 +16,7 @@
 from django.db.migrations.operations.base import Operation
 from django.db.migrations.utils import COMPILED_REGEX_TYPE, RegexObject
 from django.utils.functional import LazyObject, Promise
-from django.utils.version import get_docs_version
+from django.utils.version import PY311, get_docs_version
 
 
 class BaseSerializer:
@@ -125,8 +125,21 @@ class EnumSerializer(BaseSerializer):
     def serialize(self):
         enum_class = self.value.__class__
         module = enum_class.__module__
+        if issubclass(enum_class, enum.Flag):
+            if PY311:
+                members = list(self.value)
+            else:
+                members, _ = enum._decompose(enum_class, self.value)
+                members = reversed(members)
+        else:
+            members = (self.value,)
         return (
-            "%s.%s[%r]" % (module, enum_class.__qualname__, self.value.name),
+            " | ".join(
+                [
+                    f"{module}.{enum_class.__qualname__}[{item.name!r}]"
+                    for item in members
+                ]
+            ),
             {"import %s" % module},
         )
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-15996.py b/tests/test_repro_agent_django__django-15996.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-15996.py
@@ -0,0 +1,22 @@
+import re
+
+from django.db import models
+from django.db.migrations.writer import MigrationWriter
+from django.test import SimpleTestCase
+
+
+class RegressionTests(SimpleTestCase):
+    def test_integerfield_default_with_combined_regex_flags(self):
+        field = models.IntegerField(default=re.UNICODE | re.IGNORECASE)
+
+        serialized, imports = MigrationWriter.serialize(field)
+
+        self.assertEqual(
+            serialized,
+            "models.IntegerField(default=re.RegexFlag['UNICODE'] | "
+            "re.RegexFlag['IGNORECASE'])",
+        )
+        self.assertEqual(
+            imports,
+            {"from django.db import models", "import re"},
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/migrations/serializer\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-15996
cat coverage.cover
git checkout b30c0081d4d8a31ab7dc7f72a4c7099af606ef29
git apply /root/pre_state.patch
