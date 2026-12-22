#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4a9e54962a29c12a8b103d75f838e0e795a6974d >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4a9e54962a29c12a8b103d75f838e0e795a6974d
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[dev]
git apply -v - <<'EOF_114329324912'
diff --git a/seaborn/_core/scales.py b/seaborn/_core/scales.py
--- a/seaborn/_core/scales.py
+++ b/seaborn/_core/scales.py
@@ -346,7 +346,7 @@ def _setup(
                 vmin, vmax = data.min(), data.max()
             else:
                 vmin, vmax = new.norm
-            vmin, vmax = axis.convert_units((vmin, vmax))
+            vmin, vmax = map(float, axis.convert_units((vmin, vmax)))
             a = forward(vmin)
             b = forward(vmax) - forward(vmin)
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_mwaskom__seaborn-3190.py b/tests/test_repro_agent_mwaskom__seaborn-3190.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_mwaskom__seaborn-3190.py
@@ -0,0 +1,9 @@
+import seaborn.objects as so
+
+
+def test_boolean_color_mapping_defaults_to_nominal():
+    p = so.Plot(["a", "b"], [1, 2], color=[True, False]).add(so.Bar()).plot()
+
+    assert hasattr(p, "_figure")
+    assert p._figure is not None
+    assert len(p._figure.axes) == 1

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(seaborn/_core/scales\.py)' -m pytest --no-header -rA tests/test_repro_agent_mwaskom__seaborn-3190.py
cat coverage.cover
git checkout 4a9e54962a29c12a8b103d75f838e0e795a6974d
git apply /root/pre_state.patch
