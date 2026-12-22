#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD d597f252915ddcaaa15ccdfcb35670152cb83587 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff d597f252915ddcaaa15ccdfcb35670152cb83587
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/pylint/config/argument.py b/pylint/config/argument.py
--- a/pylint/config/argument.py
+++ b/pylint/config/argument.py
@@ -99,11 +99,20 @@ def _py_version_transformer(value: str) -> tuple[int, ...]:
     return version
 
 
+def _regex_transformer(value: str) -> Pattern[str]:
+    """Return `re.compile(value)`."""
+    try:
+        return re.compile(value)
+    except re.error as e:
+        msg = f"Error in provided regular expression: {value} beginning at index {e.pos}: {e.msg}"
+        raise argparse.ArgumentTypeError(msg)
+
+
 def _regexp_csv_transfomer(value: str) -> Sequence[Pattern[str]]:
     """Transforms a comma separated list of regular expressions."""
     patterns: list[Pattern[str]] = []
     for pattern in _csv_transformer(value):
-        patterns.append(re.compile(pattern))
+        patterns.append(_regex_transformer(pattern))
     return patterns
 
 
@@ -130,7 +139,7 @@ def _regexp_paths_csv_transfomer(value: str) -> Sequence[Pattern[str]]:
     "non_empty_string": _non_empty_string_transformer,
     "path": _path_transformer,
     "py_version": _py_version_transformer,
-    "regexp": re.compile,
+    "regexp": _regex_transformer,
     "regexp_csv": _regexp_csv_transfomer,
     "regexp_paths_csv": _regexp_paths_csv_transfomer,
     "string": pylint_utils._unquote,

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_pylint-dev__pylint-7228.py b/tests/test_repro_agent_pylint-dev__pylint-7228.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_pylint-dev__pylint-7228.py
@@ -0,0 +1,29 @@
+# Licensed under the GPL: https://www.gnu.org/licenses/old-licenses/gpl-2.0.html
+# For details: https://github.com/PyCQA/pylint/blob/main/LICENSE
+# Copyright (c) https://github.com/PyCQA/pylint/blob/main/CONTRIBUTORS.txt
+
+from __future__ import annotations
+
+from pathlib import Path
+
+import pytest
+
+from pylint.testutils._run import _Run as Run
+
+
+def test_function_rgx_with_unicode_property_escape_in_rcfile(tmp_path: Path) -> None:
+    """Pylint should accept Unicode property escapes in naming regex config."""
+    rcfile = tmp_path / "pylintrc"
+    rcfile.write_text(
+        """[BASIC]
+function-rgx=[\\p{Han}a-z_][\\p{Han}a-z0-9_]{2,30}$
+""",
+        encoding="utf-8",
+    )
+
+    empty_module = Path(__file__).parent / "regrtest_data" / "empty.py"
+
+    with pytest.raises(SystemExit) as excinfo:
+        Run([f"--rcfile={rcfile}", str(empty_module)])
+
+    assert excinfo.value.code == 0

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(pylint/config/argument\.py)' -m pytest --no-header -rA  -p no:cacheprovider tests/test_repro_agent_pylint-dev__pylint-7228.py
cat coverage.cover
git checkout d597f252915ddcaaa15ccdfcb35670152cb83587
git apply /root/pre_state.patch
