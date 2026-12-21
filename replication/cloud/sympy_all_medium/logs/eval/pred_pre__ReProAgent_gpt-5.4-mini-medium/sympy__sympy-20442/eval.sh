#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 1abbc0ac3e552cb184317194e5d5c5b9dd8fb640 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 1abbc0ac3e552cb184317194e5d5c5b9dd8fb640
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-20442.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-20442.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-20442.py
@@ -0,0 +1,8 @@
+from sympy.physics.units import joule, second
+from sympy.physics.units.util import convert_to
+
+
+def test_convert_to_preserves_expression_with_orthogonal_units():
+    # Regression test for the bug where convert_to(joule*second, joule)
+    # returned joule**(7/9) instead of leaving the expression unchanged.
+    assert convert_to(joule * second, joule) == joule * second

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/physics/units/util\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-20442.p
cat coverage.cover
git checkout 1abbc0ac3e552cb184317194e5d5c5b9dd8fb640
git apply /root/pre_state.patch
