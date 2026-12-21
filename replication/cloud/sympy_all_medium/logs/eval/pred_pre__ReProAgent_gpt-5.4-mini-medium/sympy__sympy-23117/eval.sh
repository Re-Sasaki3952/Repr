#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD c5cef2499d6eed024b0db5c792d6ec7c53baa470 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff c5cef2499d6eed024b0db5c792d6ec7c53baa470
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-23117.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-23117.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-23117.py
@@ -0,0 +1,10 @@
+from sympy import Array, ImmutableDenseNDimArray
+
+
+def test_array_empty_construction():
+    a = Array([])
+
+    assert a.shape == (0,)
+    assert len(a) == 0
+    assert a.rank() == 1
+    assert a == ImmutableDenseNDimArray([], shape=(0,))

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/tensor/array/ndim_array\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-23117.p
cat coverage.cover
git checkout c5cef2499d6eed024b0db5c792d6ec7c53baa470
git apply /root/pre_state.patch
