#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 94621cef29f80282436d73e8d2c0aa76dab81273 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 94621cef29f80282436d73e8d2c0aa76dab81273
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[dev]
git apply -v - <<'EOF_114329324912'
diff --git a/seaborn/_oldcore.py b/seaborn/_oldcore.py
--- a/seaborn/_oldcore.py
+++ b/seaborn/_oldcore.py
@@ -149,6 +149,13 @@ def _lookup_single(self, key):
             # Use a value that's in the original data vector
             value = self.lookup_table[key]
         except KeyError:
+
+            if self.norm is None:
+                # Currently we only get here in scatterplot with hue_order,
+                # because scatterplot does not consider hue a grouping variable
+                # So unused hue levels are in the data, but not the lookup table
+                return (0, 0, 0, 0)
+
             # Use the colormap to interpolate between existing datapoints
             # (e.g. in the context of making a continuous legend)
             try:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_mwaskom__seaborn-2848.py b/tests/test_repro_agent_mwaskom__seaborn-2848.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_mwaskom__seaborn-2848.py
@@ -0,0 +1,36 @@
+import matplotlib as mpl
+
+mpl.use("Agg")
+
+import matplotlib.pyplot as plt
+import numpy as np
+import pandas as pd
+
+from seaborn import axisgrid as ag
+
+
+def test_pairplot_hue_order_subset_ignores_missing_hue_levels():
+    df = pd.DataFrame(
+        {
+            "x": np.arange(9),
+            "y": np.arange(9) + 10,
+            "z": np.arange(9) + 20,
+            "a": pd.Categorical(list("aaabbbccc"), categories=list("abc")),
+        }
+    )
+
+    # Use diag_kind=None to avoid unrelated diagonal histogram/kde paths that
+    # depend on pandas options not available in the current environment.
+    g = ag.pairplot(df, hue="a", hue_order=list("ab"), diag_kind=None)
+    try:
+        legend_labels = [text.get_text() for text in g._legend.get_texts()]
+        assert legend_labels == ["a", "b"]
+
+        # The missing hue level ("c") should be ignored, not plotted.
+        for i, j in zip(*np.triu_indices_from(g.axes, 1)):
+            assert len(g.axes[i, j].collections) == 2
+
+        for i, j in zip(*np.tril_indices_from(g.axes, -1)):
+            assert len(g.axes[i, j].collections) == 2
+    finally:
+        plt.close("all")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(seaborn/_oldcore\.py)' -m pytest --no-header -rA tests/test_repro_agent_mwaskom__seaborn-2848.py
cat coverage.cover
git checkout 94621cef29f80282436d73e8d2c0aa76dab81273
git apply /root/pre_state.patch
