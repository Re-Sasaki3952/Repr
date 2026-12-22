#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD e6e300e729dd33956e5448d8be9a0b1540b4e53a >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff e6e300e729dd33956e5448d8be9a0b1540b4e53a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/src/_pytest/skipping.py b/src/_pytest/skipping.py
--- a/src/_pytest/skipping.py
+++ b/src/_pytest/skipping.py
@@ -291,7 +291,8 @@ def pytest_runtest_makereport(item: Item, call: CallInfo[None]):
             else:
                 rep.outcome = "passed"
                 rep.wasxfail = xfailed.reason
-    elif (
+
+    if (
         item._store.get(skipped_by_mark_key, True)
         and rep.skipped
         and type(rep.longrepr) is tuple

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-7432.py b/testing/test_repro_agent_pytest-dev__pytest-7432.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-7432.py
@@ -0,0 +1,19 @@
+def test_runxfail_does_not_change_skip_location(testdir):
+    p = testdir.makepyfile(
+        test_foo=(
+            "import pytest\n"
+            "@pytest.mark.skip\n"
+            "def test_skip_location():\n"
+            "    assert 0\n"
+        )
+    )
+
+    result = testdir.runpytest(p, "-rs", "--runxfail")
+
+    result.stdout.fnmatch_lines(
+        [
+            "*SKIPPED [1] *test_foo.py:3: unconditional skip*",
+            "*1 skipped*",
+        ]
+    )
+    assert result.ret == 0

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/skipping\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-7432.py
cat coverage.cover
git checkout e6e300e729dd33956e5448d8be9a0b1540b4e53a
git apply /root/pre_state.patch
