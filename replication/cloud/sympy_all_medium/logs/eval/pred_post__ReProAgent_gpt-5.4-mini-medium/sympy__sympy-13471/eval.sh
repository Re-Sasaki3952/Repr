#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3546ac7ed78e1780c1a76929864bb33330055740 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3546ac7ed78e1780c1a76929864bb33330055740
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/core/numbers.py b/sympy/core/numbers.py
--- a/sympy/core/numbers.py
+++ b/sympy/core/numbers.py
@@ -1042,6 +1042,11 @@ def __new__(cls, num, dps=None, prec=None, precision=None):
                 # it's a hexadecimal (coming from a pickled object)
                 # assume that it is in standard form
                 num = list(num)
+                # If we're loading an object pickled in Python 2 into
+                # Python 3, we may need to strip a tailing 'L' because
+                # of a shim for int on Python 3, see issue #13470.
+                if num[1].endswith('L'):
+                    num[1] = num[1][:-1]
                 num[1] = long(num[1], 16)
                 _mpf_ = tuple(num)
             else:

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-13471.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-13471.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-13471.py
@@ -0,0 +1,22 @@
+import pickle
+
+from sympy.core.numbers import Float
+from sympy.core.symbol import Symbol
+
+
+def test_pickle_float_expression_py2_to_py3_roundtrip():
+    x = Symbol('x')
+
+    # Protocol-2 pickle of `x + 1.0` with the Float mantissa written in the
+    # Python 2 style (`'1L'`) to reproduce the cross-version unpickling bug.
+    data = (
+        b'\x80\x02csympy.core.add\nAdd\nq\x00csympy.core.numbers\nFloat\nq\x01('
+        b'K\x00X\x02\x00\x00\x001Lq\x02K\x00K\x01tq\x03\x85q\x04Rq\x05}q\x06X'
+        b'\x05\x00\x00\x00_precq\x07K5sbcsympy.core.symbol\nSymbol\nq\x08X\x01'
+        b'\x00\x00\x00xq\t\x85q\nRq\x0b}q\x0cX\x0c\x00\x00\x00_assumptionsq\r'
+        b'csympy.core.assumptions\nStdFactKB\nq\x0e)\x81q\x0fX\x0b\x00\x00\x00'
+        b'commutativeq\x10\x88s}q\x11X\n\x00\x00\x00_generatorq\x12}q\x13sbsb'
+        b'\x86q\x14Rq\x15}q\x16b.'
+    )
+
+    assert pickle.loads(data) == x + Float('1.0')

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/core/numbers\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-13471.p
cat coverage.cover
git checkout 3546ac7ed78e1780c1a76929864bb33330055740
git apply /root/pre_state.patch
