#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD e2ee3144ed6e241dea8d96215fcdca18b3892551 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff e2ee3144ed6e241dea8d96215fcdca18b3892551
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/src/_pytest/_code/source.py b/src/_pytest/_code/source.py
--- a/src/_pytest/_code/source.py
+++ b/src/_pytest/_code/source.py
@@ -149,6 +149,11 @@ def get_statement_startend2(lineno: int, node: ast.AST) -> Tuple[int, Optional[i
     values: List[int] = []
     for x in ast.walk(node):
         if isinstance(x, (ast.stmt, ast.ExceptHandler)):
+            # Before Python 3.8, the lineno of a decorated class or function pointed at the decorator.
+            # Since Python 3.8, the lineno points to the class/def, so need to include the decorators.
+            if isinstance(x, (ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
+                for d in x.decorator_list:
+                    values.append(d.lineno - 1)
             values.append(x.lineno - 1)
             for name in ("finalbody", "orelse"):
                 val: Optional[List[ast.stmt]] = getattr(x, name, None)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-9359.py b/testing/test_repro_agent_pytest-dev__pytest-9359.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-9359.py
@@ -0,0 +1,24 @@
+import pytest
+
+
+def t(foo):
+    return foo
+
+
+def test_traceback_source_does_not_include_decorator_from_following_nested_function():
+    def outer():
+        assert 1 == (3 + 2) * (6 + 9)
+
+        @t
+        def inner():
+            return 2
+
+    with pytest.raises(AssertionError) as excinfo:
+        outer()
+
+    source = excinfo.traceback[-1].getsource()
+    assert source is not None
+    assert source.deindent().lines == [
+        "def outer():",
+        "    assert 1 == (3 + 2) * (6 + 9)",
+    ]

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/_code/source\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-9359.py
cat coverage.cover
git checkout e2ee3144ed6e241dea8d96215fcdca18b3892551
git apply /root/pre_state.patch
