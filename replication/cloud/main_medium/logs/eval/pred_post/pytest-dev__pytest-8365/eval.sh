#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4964b468c83c06971eb743fbc57cc404f760c573 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4964b468c83c06971eb743fbc57cc404f760c573
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/src/_pytest/tmpdir.py b/src/_pytest/tmpdir.py
--- a/src/_pytest/tmpdir.py
+++ b/src/_pytest/tmpdir.py
@@ -115,7 +115,12 @@ def getbasetemp(self) -> Path:
             # use a sub-directory in the temproot to speed-up
             # make_numbered_dir() call
             rootdir = temproot.joinpath(f"pytest-of-{user}")
-            rootdir.mkdir(exist_ok=True)
+            try:
+                rootdir.mkdir(exist_ok=True)
+            except OSError:
+                # getuser() likely returned illegal characters for the platform, use unknown back off mechanism
+                rootdir = temproot.joinpath("pytest-of-unknown")
+                rootdir.mkdir(exist_ok=True)
             basetemp = make_numbered_dir_with_cleanup(
                 prefix="pytest-", root=rootdir, keep=3, lock_timeout=LOCK_TIMEOUT
             )

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-8365.py b/testing/test_repro_agent_pytest-dev__pytest-8365.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-8365.py
@@ -0,0 +1,27 @@
+import getpass
+import os
+
+
+def test_tmpdir_factory_fails_for_illegal_username(pytester, monkeypatch):
+    # Simulate a domain-qualified username containing a path separator.
+    # On Windows this becomes a backslash; on POSIX it becomes a slash.
+    monkeypatch.setattr(
+        getpass,
+        "getuser",
+        lambda: f"contoso{os.sep}john_doe",
+    )
+
+    pytester.makepyfile(
+        """
+        def test_uses_tmpdir(tmpdir):
+            assert tmpdir.isdir()
+        """
+    )
+
+    # This exercises TempPathFactory.getbasetemp() without the --basetemp override
+    # that would otherwise bypass the bug.
+    result = pytester.runpytest_inprocess("-rA")
+
+    # After the fix, pytest must sanitize the username and the inner run passes.
+    # Before the fix, setup fails while creating pytest-of-<username>/...
+    result.assert_outcomes(passed=1)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/tmpdir\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-8365.py
cat coverage.cover
git checkout 4964b468c83c06971eb743fbc57cc404f760c573
git apply /root/pre_state.patch
