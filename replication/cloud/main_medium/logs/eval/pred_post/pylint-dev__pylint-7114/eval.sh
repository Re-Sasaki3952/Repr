#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 397c1703e8ae6349d33f7b99f45b2ccaf581e666 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 397c1703e8ae6349d33f7b99f45b2ccaf581e666
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/pylint/lint/expand_modules.py b/pylint/lint/expand_modules.py
--- a/pylint/lint/expand_modules.py
+++ b/pylint/lint/expand_modules.py
@@ -82,8 +82,10 @@ def expand_modules(
             continue
         module_path = get_python_path(something)
         additional_search_path = [".", module_path] + path
-        if os.path.exists(something):
-            # this is a file or a directory
+        if os.path.isfile(something) or os.path.exists(
+            os.path.join(something, "__init__.py")
+        ):
+            # this is a file or a directory with an explicit __init__.py
             try:
                 modname = ".".join(
                     modutils.modpath_from_file(something, path=additional_search_path)
@@ -103,9 +105,7 @@ def expand_modules(
                 )
                 if filepath is None:
                     continue
-            except (ImportError, SyntaxError) as ex:
-                # The SyntaxError is a Python bug and should be
-                # removed once we move away from imp.find_module: https://bugs.python.org/issue10588
+            except ImportError as ex:
                 errors.append({"key": "fatal", "mod": modname, "ex": ex})
                 continue
         filepath = os.path.normpath(filepath)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_pylint-dev__pylint-7114.py b/tests/test_repro_agent_pylint-dev__pylint-7114.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_pylint-dev__pylint-7114.py
@@ -0,0 +1,38 @@
+# Licensed under the GPL: https://www.gnu.org/licenses/old-licenses/gpl-2.0.html
+# For details: https://github.com/PyCQA/pylint/blob/main/LICENSE
+
+from __future__ import annotations
+
+import os
+import shutil
+import tempfile
+from contextlib import contextmanager
+from pathlib import Path
+from typing import Iterator
+
+from pylint.testutils import create_files
+from pylint.testutils._run import _Run as Run
+
+
+@contextmanager
+def tempdir() -> Iterator[str]:
+    """Create a temporary directory and chdir into it."""
+    cwd = os.getcwd()
+    tmp = tempfile.mkdtemp()
+    os.chdir(tmp)
+    try:
+        yield tmp
+    finally:
+        os.chdir(cwd)
+        shutil.rmtree(tmp)
+
+
+def test_linting_directory_with_same_named_module_and_sibling_import() -> None:
+    """Linting a directory should not synthesize a missing __init__.py."""
+    with tempdir():
+        create_files(["a/a.py", "a/b.py"])
+        Path("r.py").write_text("from a import b\n", encoding="utf-8")
+
+        run = Run(["-E", "r.py", "a"], exit=False)
+
+        assert not run.linter.stats.by_msg, run.linter.stats.by_msg

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(pylint/lint/expand_modules\.py)' -m pytest --no-header -rA  -p no:cacheprovider tests/test_repro_agent_pylint-dev__pylint-7114.py
cat coverage.cover
git checkout 397c1703e8ae6349d33f7b99f45b2ccaf581e666
git apply /root/pre_state.patch
