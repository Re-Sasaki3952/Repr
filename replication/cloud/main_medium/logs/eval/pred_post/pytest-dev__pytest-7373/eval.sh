#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7b77fc086aab8b3a8ebc890200371884555eea1e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7b77fc086aab8b3a8ebc890200371884555eea1e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/src/_pytest/mark/evaluate.py b/src/_pytest/mark/evaluate.py
--- a/src/_pytest/mark/evaluate.py
+++ b/src/_pytest/mark/evaluate.py
@@ -10,25 +10,14 @@
 from ..outcomes import fail
 from ..outcomes import TEST_OUTCOME
 from .structures import Mark
-from _pytest.config import Config
 from _pytest.nodes import Item
-from _pytest.store import StoreKey
 
 
-evalcache_key = StoreKey[Dict[str, Any]]()
+def compiled_eval(expr: str, d: Dict[str, object]) -> Any:
+    import _pytest._code
 
-
-def cached_eval(config: Config, expr: str, d: Dict[str, object]) -> Any:
-    default = {}  # type: Dict[str, object]
-    evalcache = config._store.setdefault(evalcache_key, default)
-    try:
-        return evalcache[expr]
-    except KeyError:
-        import _pytest._code
-
-        exprcode = _pytest._code.compile(expr, mode="eval")
-        evalcache[expr] = x = eval(exprcode, d)
-        return x
+    exprcode = _pytest._code.compile(expr, mode="eval")
+    return eval(exprcode, d)
 
 
 class MarkEvaluator:
@@ -98,7 +87,7 @@ def _istrue(self) -> bool:
                     self.expr = expr
                     if isinstance(expr, str):
                         d = self._getglobals()
-                        result = cached_eval(self.item.config, expr, d)
+                        result = compiled_eval(expr, d)
                     else:
                         if "reason" not in mark.kwargs:
                             # XXX better be checked at collection time

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-7373.py b/testing/test_repro_agent_pytest-dev__pytest-7373.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-7373.py
@@ -0,0 +1,24 @@
+def test_skipif_string_condition_cache_uses_module_globals(testdir):
+    testdir.makepyfile(
+        test_module_1="""
+            import pytest
+
+            skip = True
+
+            @pytest.mark.skipif("skip")
+            def test_should_skip():
+                assert False
+        """,
+        test_module_2="""
+            import pytest
+
+            skip = False
+
+            @pytest.mark.skipif("skip")
+            def test_should_not_skip():
+                assert True
+        """,
+    )
+
+    result = testdir.runpytest("-rA")
+    result.assert_outcomes(skipped=1, passed=1)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/mark/evaluate\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-7373.py
cat coverage.cover
git checkout 7b77fc086aab8b3a8ebc890200371884555eea1e
git apply /root/pre_state.patch
