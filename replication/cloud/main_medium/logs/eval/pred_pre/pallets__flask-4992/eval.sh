#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 4c288bc97ea371817199908d0d9b12de9dae327e >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 4c288bc97ea371817199908d0d9b12de9dae327e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_pallets__flask-4992.py b/tests/test_repro_agent_pallets__flask-4992.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_pallets__flask-4992.py
@@ -0,0 +1,14 @@
+import pytest
+import flask
+
+tomllib = pytest.importorskip("tomllib")
+
+
+def test_config_from_file_tomllib_binary_mode(tmp_path):
+    config_file = tmp_path / "config.toml"
+    config_file.write_text('FOO = "bar"\n', encoding="utf-8")
+
+    app = flask.Flask(__name__, root_path=str(tmp_path))
+
+    assert app.config.from_file("config.toml", tomllib.load, mode="rb") is True
+    assert app.config["FOO"] == "bar"

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/flask/config\.py)' -m pytest --no-header -rA  -p no:cacheprovider tests/test_repro_agent_pallets__flask-4992.py
cat coverage.cover
git checkout 4c288bc97ea371817199908d0d9b12de9dae327e
git apply /root/pre_state.patch
