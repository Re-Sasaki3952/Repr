#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4787fd64a4ca0dba5528b5651bddd254102fe9f3 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4787fd64a4ca0dba5528b5651bddd254102fe9f3
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/src/_pytest/_io/saferepr.py b/src/_pytest/_io/saferepr.py
--- a/src/_pytest/_io/saferepr.py
+++ b/src/_pytest/_io/saferepr.py
@@ -20,7 +20,7 @@ def _format_repr_exception(exc: BaseException, obj: Any) -> str:
     except BaseException as exc:
         exc_info = "unpresentable exception ({})".format(_try_repr_or_str(exc))
     return "<[{} raised in repr()] {} object at 0x{:x}>".format(
-        exc_info, obj.__class__.__name__, id(obj)
+        exc_info, type(obj).__name__, id(obj)
     )
 
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-7168.py b/testing/test_repro_agent_pytest-dev__pytest-7168.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-7168.py
@@ -0,0 +1,37 @@
+import os
+import subprocess
+import sys
+from pathlib import Path
+
+
+def test_saferepr_handles_repr_failure_even_if_getattribute_is_broken():
+    repo_root = Path(__file__).resolve().parents[1]
+    env = os.environ.copy()
+    src_path = str(repo_root / "src")
+    env["PYTHONPATH"] = src_path + os.pathsep + env["PYTHONPATH"] if env.get("PYTHONPATH") else src_path
+
+    code = """
+from _pytest._io.saferepr import saferepr
+
+class SomeClass:
+    def __getattribute__(self, attr):
+        raise ValueError("broken")
+
+    def __repr__(self):
+        raise ValueError("broken")
+
+print(saferepr(SomeClass()))
+"""
+
+    result = subprocess.run(
+        [sys.executable, "-c", code],
+        cwd=str(repo_root),
+        env=env,
+        stdout=subprocess.PIPE,
+        stderr=subprocess.PIPE,
+        text=True,
+    )
+
+    assert result.returncode == 0, result.stderr
+    assert "raised in repr()" in result.stdout
+    assert "SomeClass object" in result.stdout

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/_io/saferepr\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-7168.py
cat coverage.cover
git checkout 4787fd64a4ca0dba5528b5651bddd254102fe9f3
git apply /root/pre_state.patch
