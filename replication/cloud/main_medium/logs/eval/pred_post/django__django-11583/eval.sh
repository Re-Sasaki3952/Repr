#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 60dc957a825232fdda9138e2f8878b2ca407a7c9 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 60dc957a825232fdda9138e2f8878b2ca407a7c9
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/utils/autoreload.py b/django/utils/autoreload.py
--- a/django/utils/autoreload.py
+++ b/django/utils/autoreload.py
@@ -143,6 +143,10 @@ def iter_modules_and_files(modules, extra_files):
             # The module could have been removed, don't fail loudly if this
             # is the case.
             continue
+        except ValueError as e:
+            # Network filesystems may return null bytes in file paths.
+            logger.debug('"%s" raised when resolving path: "%s"' % (str(e), path))
+            continue
         results.add(resolved_path)
     return frozenset(results)
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11583.py b/tests/test_repro_agent_django__django-11583.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11583.py
@@ -0,0 +1,22 @@
+import types
+
+from django.test import SimpleTestCase
+from django.utils import autoreload
+
+
+class TestIterModulesAndFiles(SimpleTestCase):
+    def test_embedded_null_byte_in_module_origin_is_ignored(self):
+        autoreload.iter_modules_and_files.cache_clear()
+        self.addCleanup(autoreload.iter_modules_and_files.cache_clear)
+
+        module = types.ModuleType("test_module")
+        module.__spec__ = types.SimpleNamespace(
+            has_location=True,
+            origin="bad\x00path.py",
+            loader=None,
+        )
+
+        self.assertEqual(
+            autoreload.iter_modules_and_files((module,), frozenset()),
+            frozenset(),
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/utils/autoreload\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11583
cat coverage.cover
git checkout 60dc957a825232fdda9138e2f8878b2ca407a7c9
git apply /root/pre_state.patch
