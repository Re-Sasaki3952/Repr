#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3c5eca2ded3dd2b59ebaf23eb289453b5d2930f0 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3c5eca2ded3dd2b59ebaf23eb289453b5d2930f0
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/pylint/lint/expand_modules.py b/pylint/lint/expand_modules.py
--- a/pylint/lint/expand_modules.py
+++ b/pylint/lint/expand_modules.py
@@ -52,6 +52,7 @@ def _is_ignored_file(
     ignore_list_re: list[Pattern[str]],
     ignore_list_paths_re: list[Pattern[str]],
 ) -> bool:
+    element = os.path.normpath(element)
     basename = os.path.basename(element)
     return (
         basename in ignore_list

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_pylint-dev__pylint-7080.py b/tests/test_repro_agent_pylint-dev__pylint-7080.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_pylint-dev__pylint-7080.py
@@ -0,0 +1,49 @@
+from __future__ import annotations
+
+import subprocess
+import sys
+from pathlib import Path
+
+
+def test_recursive_respects_ignore_paths_in_pyproject(
+    tmp_path: Path, monkeypatch
+) -> None:
+    src_dir = tmp_path / "src"
+    gen_dir = src_dir / "gen"
+    gen_dir.mkdir(parents=True)
+
+    (src_dir / "main.py").write_text(
+        '"""Clean module."""\nvalue = 1\n',
+        encoding="utf-8",
+    )
+    (gen_dir / "bad.py").write_text(
+        '"""Generated module."""\n'
+        "\n"
+        "def BadName():\n"
+        "    return 1\n",
+        encoding="utf-8",
+    )
+
+    (tmp_path / "pyproject.toml").write_text(
+        """
+[tool.pylint.main]
+ignore-paths = ["^src/gen/.*$"]
+""".lstrip(),
+        encoding="utf-8",
+    )
+
+    monkeypatch.chdir(tmp_path)
+
+    completed = subprocess.run(
+        [sys.executable, "-m", "pylint", "--recursive=y", "src/"],
+        cwd=tmp_path,
+        capture_output=True,
+        text=True,
+        check=False,
+    )
+
+    output = (completed.stdout + "\n" + completed.stderr).replace("\\", "/")
+
+    assert completed.returncode == 0, output
+    assert "src/gen/bad.py" not in output, output
+    assert "src/gen/" not in output, output

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(pylint/lint/expand_modules\.py)' -m pytest --no-header -rA  -p no:cacheprovider tests/test_repro_agent_pylint-dev__pylint-7080.py
cat coverage.cover
git checkout 3c5eca2ded3dd2b59ebaf23eb289453b5d2930f0
git apply /root/pre_state.patch
