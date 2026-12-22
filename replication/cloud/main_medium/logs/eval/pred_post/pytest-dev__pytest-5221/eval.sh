#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4a2fdce62b73944030cff9b3e52862868ca9584d >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4a2fdce62b73944030cff9b3e52862868ca9584d
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/src/_pytest/python.py b/src/_pytest/python.py
--- a/src/_pytest/python.py
+++ b/src/_pytest/python.py
@@ -1342,17 +1342,19 @@ def _showfixtures_main(config, session):
                 currentmodule = module
         if verbose <= 0 and argname[0] == "_":
             continue
+        tw.write(argname, green=True)
+        if fixturedef.scope != "function":
+            tw.write(" [%s scope]" % fixturedef.scope, cyan=True)
         if verbose > 0:
-            funcargspec = "%s -- %s" % (argname, bestrel)
-        else:
-            funcargspec = argname
-        tw.line(funcargspec, green=True)
+            tw.write(" -- %s" % bestrel, yellow=True)
+        tw.write("\n")
         loc = getlocation(fixturedef.func, curdir)
         doc = fixturedef.func.__doc__ or ""
         if doc:
             write_docstring(tw, doc)
         else:
             tw.line("    %s: no docstring available" % (loc,), red=True)
+        tw.line()
 
 
 def write_docstring(tw, doc, indent="    "):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/testing/test_repro_agent_pytest-dev__pytest-5221.py b/testing/test_repro_agent_pytest-dev__pytest-5221.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/testing/test_repro_agent_pytest-dev__pytest-5221.py
@@ -0,0 +1,19 @@
+def test_show_fixtures_includes_scope(testdir):
+    p = testdir.makepyfile(
+        test_sample='''
+        import pytest
+
+        @pytest.fixture(scope="module")
+        def arg1():
+            """ hello world """
+            return 1
+        '''
+    )
+
+    result = testdir.runpytest("--fixtures", "-v", p)
+    result.stdout.fnmatch_lines(
+        [
+            "*arg1*module*",
+            "*hello world*",
+        ]
+    )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/_pytest/python\.py)' -m pytest -rA testing/test_repro_agent_pytest-dev__pytest-5221.py
cat coverage.cover
git checkout 4a2fdce62b73944030cff9b3e52862868ca9584d
git apply /root/pre_state.patch
