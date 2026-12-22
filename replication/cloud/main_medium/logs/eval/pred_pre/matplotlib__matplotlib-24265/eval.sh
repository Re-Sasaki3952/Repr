#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD e148998d9bed9d1b53a91587ad48f9bb43c7737f >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff e148998d9bed9d1b53a91587ad48f9bb43c7737f
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24265.py b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24265.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24265.py
@@ -0,0 +1,8 @@
+import matplotlib.pyplot as plt
+
+
+def test_seaborn_colorblind_style_library_alias():
+    assert (
+        plt.style.library["seaborn-colorblind"]
+        == plt.style.library["seaborn-v0_8-colorblind"]
+    )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(lib/matplotlib/style/core\.py)' -m pytest --no-header -rA  -p no:cacheprovider lib/matplotlib/tests/test_repro_agent_matplotlib__matplotlib-24265.py
cat coverage.cover
git checkout e148998d9bed9d1b53a91587ad48f9bb43c7737f
git apply /root/pre_state.patch
