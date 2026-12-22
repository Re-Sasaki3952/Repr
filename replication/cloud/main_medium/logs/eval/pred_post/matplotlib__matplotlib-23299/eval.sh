#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3eadeacc06c9f2ddcdac6ae39819faa9fbee9e39 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3eadeacc06c9f2ddcdac6ae39819faa9fbee9e39
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/__init__.py b/lib/matplotlib/__init__.py
--- a/lib/matplotlib/__init__.py
+++ b/lib/matplotlib/__init__.py
@@ -1059,6 +1059,8 @@ def rc_context(rc=None, fname=None):
     """
     Return a context manager for temporarily changing rcParams.
 
+    The :rc:`backend` will not be reset by the context manager.
+
     Parameters
     ----------
     rc : dict
@@ -1087,7 +1089,8 @@ def rc_context(rc=None, fname=None):
              plt.plot(x, y)  # uses 'print.rc'
 
     """
-    orig = rcParams.copy()
+    orig = dict(rcParams.copy())
+    del orig['backend']
     try:
         if fname:
             rc_file(fname)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23299.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23299.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23299.py
@@ -0,0 +1,43 @@
+import os
+import subprocess
+import sys
+import textwrap
+
+
+def test_get_backend_does_not_clear_gcf_figures_created_in_rc_context(tmp_path):
+    env = os.environ.copy()
+    env.pop("MPLBACKEND", None)
+    env["MPLCONFIGDIR"] = str(tmp_path)
+    env["DISPLAY"] = ""
+    env["WAYLAND_DISPLAY"] = ""
+
+    code = textwrap.dedent(
+        """
+        import matplotlib as mpl
+        import matplotlib.pyplot as plt
+        from matplotlib import rc_context
+
+        plt.close("all")
+
+        with rc_context():
+            fig = plt.figure()
+
+        before = mpl._pylab_helpers.Gcf.figs.copy()
+        assert len(before) == 1
+        assert fig.number in before
+
+        mpl.get_backend()
+
+        after = mpl._pylab_helpers.Gcf.figs.copy()
+        assert before == after, f"before={before!r}\\nafter={after!r}"
+        """
+    )
+
+    proc = subprocess.run(
+        [sys.executable, "-c", code],
+        env=env,
+        capture_output=True,
+        text=True,
+    )
+
+    assert proc.returncode == 0, f"stdout:\\n{proc.stdout}\\nstderr:\\n{proc.stderr}"

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/__init__\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23299.py
cat coverage.cover
git checkout 3eadeacc06c9f2ddcdac6ae39819faa9fbee9e39
git apply /root/pre_state.patch
