#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f35ad6411f86a15dd78db39c29d1e5291f66f9b5 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f35ad6411f86a15dd78db39c29d1e5291f66f9b5
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-14396.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-14396.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-14396.py
@@ -0,0 +1,9 @@
+"""Regression test for Poly domain string parsing."""
+
+from sympy.abc import y, z
+from sympy.polys.domains import RR
+from sympy.polys.polyoptions import Domain
+
+
+def test_Domain_preprocess_RR_polynomial_domain():
+    assert Domain.preprocess('RR[y,z]') == RR[y, z]

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/polys/polyoptions\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-14396.p
cat coverage.cover
git checkout f35ad6411f86a15dd78db39c29d1e5291f66f9b5
git apply /root/pre_state.patch
