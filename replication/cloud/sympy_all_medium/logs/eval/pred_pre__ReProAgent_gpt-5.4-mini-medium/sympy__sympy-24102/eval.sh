#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 58598660a3f6ab3d918781c4988c2e4b2bdd9297 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 58598660a3f6ab3d918781c4988c2e4b2bdd9297
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/sympy/polys/tests/test_repro_agent_sympy__sympy-24102.py b/sympy/polys/tests/test_repro_agent_sympy__sympy-24102.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/sympy/polys/tests/test_repro_agent_sympy__sympy-24102.py
@@ -0,0 +1,8 @@
+# -*- coding: utf-8 -*-
+
+from sympy import symbols
+from sympy.parsing.mathematica import parse_mathematica
+
+
+def test_parse_mathematica_unicode_identifier():
+    assert parse_mathematica("λ") == symbols("λ")

EOF_114329324912
PYTHONWARNINGS='ignore::UserWarning,ignore::SyntaxWarning' python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sympy/parsing/mathematica\.py)' bin/test -C --verbose sympy/polys/tests/test_repro_agent_sympy__sympy-24102.p
cat coverage.cover
git checkout 58598660a3f6ab3d918781c4988c2e4b2bdd9297
git apply /root/pre_state.patch
