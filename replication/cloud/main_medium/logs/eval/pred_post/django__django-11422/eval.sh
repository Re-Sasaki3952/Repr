#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD df46b329e0900e9e4dc1d60816c1dce6dfc1094e >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff df46b329e0900e9e4dc1d60816c1dce6dfc1094e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/utils/autoreload.py b/django/utils/autoreload.py
--- a/django/utils/autoreload.py
+++ b/django/utils/autoreload.py
@@ -114,7 +114,15 @@ def iter_modules_and_files(modules, extra_files):
         # During debugging (with PyDev) the 'typing.io' and 'typing.re' objects
         # are added to sys.modules, however they are types not modules and so
         # cause issues here.
-        if not isinstance(module, ModuleType) or getattr(module, '__spec__', None) is None:
+        if not isinstance(module, ModuleType):
+            continue
+        if module.__name__ == '__main__':
+            # __main__ (usually manage.py) doesn't always have a __spec__ set.
+            # Handle this by falling back to using __file__, resolved below.
+            # See https://docs.python.org/reference/import.html#main-spec
+            sys_file_paths.append(module.__file__)
+            continue
+        if getattr(module, '__spec__', None) is None:
             continue
         spec = module.__spec__
         # Modules could be loaded from places without a concrete location. If

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11422.py b/tests/test_repro_agent_django__django-11422.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11422.py
@@ -0,0 +1,27 @@
+import sys
+import tempfile
+from pathlib import Path
+from types import ModuleType
+from unittest import mock
+
+from django.test import SimpleTestCase
+from django.utils import autoreload
+
+
+class TestIterModulesAndFiles(SimpleTestCase):
+    def test_manage_py_is_tracked_as_a_python_module_file(self):
+        with tempfile.TemporaryDirectory() as tmpdir:
+            manage_py = Path(tmpdir) / "manage.py"
+            manage_py.write_text("print('sth')\n")
+
+            main_module = ModuleType("__main__")
+            main_module.__file__ = str(manage_py)
+
+            try:
+                with mock.patch.dict(sys.modules, {"__main__": main_module}):
+                    autoreload.iter_modules_and_files.cache_clear()
+                    watched_files = autoreload.iter_all_python_module_files()
+
+                self.assertIn(manage_py.resolve(), watched_files)
+            finally:
+                autoreload.iter_modules_and_files.cache_clear()

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/utils/autoreload\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11422
cat coverage.cover
git checkout df46b329e0900e9e4dc1d60816c1dce6dfc1094e
git apply /root/pre_state.patch
