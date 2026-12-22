#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 00afcc0c6d4d2e4390338127f05b8f4fdb4e7087 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 00afcc0c6d4d2e4390338127f05b8f4fdb4e7087
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26011.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26011.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26011.py
@@ -0,0 +1,13 @@
+import matplotlib.pyplot as plt
+
+
+def test_xlim_changed_emitted_on_shared_axis():
+    fig, (ax1, ax2) = plt.subplots(2, 1, sharex=True)
+
+    calls = []
+    ax2.callbacks.connect("xlim_changed", lambda axes: calls.append(axes))
+
+    ax1.set_xlim(0, 1)
+
+    assert ax2.get_xlim() == ax1.get_xlim()
+    assert calls == [ax2]

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/axis\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-26011.py
cat coverage.cover
git checkout 00afcc0c6d4d2e4390338127f05b8f4fdb4e7087
git apply /root/pre_state.patch
