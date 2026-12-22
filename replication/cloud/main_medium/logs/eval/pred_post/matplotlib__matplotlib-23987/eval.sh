#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD e98d8d085e8f53ec0467422b326f7738a2dd695e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff e98d8d085e8f53ec0467422b326f7738a2dd695e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/figure.py b/lib/matplotlib/figure.py
--- a/lib/matplotlib/figure.py
+++ b/lib/matplotlib/figure.py
@@ -2426,9 +2426,12 @@ def __init__(self,
             if isinstance(tight_layout, dict):
                 self.get_layout_engine().set(**tight_layout)
         elif constrained_layout is not None:
-            self.set_layout_engine(layout='constrained')
             if isinstance(constrained_layout, dict):
+                self.set_layout_engine(layout='constrained')
                 self.get_layout_engine().set(**constrained_layout)
+            elif constrained_layout:
+                self.set_layout_engine(layout='constrained')
+
         else:
             # everything is None, so use default:
             self.set_layout_engine(layout=layout)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23987.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23987.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23987.py
@@ -0,0 +1,27 @@
+import warnings
+
+import numpy as np
+import matplotlib.pyplot as plt
+
+
+def test_constrained_layout_false_does_not_attach_layout_engine():
+    a = np.linspace(0, 2 * np.pi, 100)
+    b = np.sin(a)
+    c = np.cos(a)
+
+    fig, ax = plt.subplots(1, 2, figsize=(8, 2), constrained_layout=False)
+    ax[0].plot(a, b)
+    ax[1].plot(a, c)
+
+    # `constrained_layout=False` should mean no constrained layout engine is
+    # attached, so subplots_adjust should work normally and emit no warning.
+    assert fig.get_layout_engine() is None
+
+    with warnings.catch_warnings(record=True) as recorded:
+        warnings.simplefilter("always")
+        fig.subplots_adjust(wspace=0)
+
+    assert recorded == []
+    assert fig.subplotpars.wspace == 0
+
+    plt.close(fig)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/figure\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-23987.py
cat coverage.cover
git checkout e98d8d085e8f53ec0467422b326f7738a2dd695e
git apply /root/pre_state.patch
