#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 182ce3dd15dfa3537391c3efaf9c3ff407d134d4 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 182ce3dd15dfa3537391c3efaf9c3ff407d134d4
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_pallets__flask-5063.py b/tests/test_repro_agent_pallets__flask-5063.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_pallets__flask-5063.py
@@ -0,0 +1,44 @@
+from click.testing import CliRunner
+
+from flask import Blueprint
+from flask import Flask
+from flask.cli import FlaskGroup
+
+
+def test_routes_shows_domain_for_subdomains():
+    app = Flask(__name__)
+    app.config["SERVER_NAME"] = "test.local"
+
+    admin_blueprint = Blueprint("admin_blueprint", __name__)
+    test_subdomain_blueprint = Blueprint("test_subdomain_blueprint", __name__)
+
+    @admin_blueprint.route("/home", endpoint="home")
+    def admin_home():
+        return "admin"
+
+    @test_subdomain_blueprint.route("/home", endpoint="home")
+    def test_home():
+        return "test"
+
+    app.register_blueprint(admin_blueprint, url_prefix="", subdomain="admin")
+    app.register_blueprint(test_subdomain_blueprint, url_prefix="", subdomain="test")
+
+    result = CliRunner().invoke(FlaskGroup(create_app=lambda: app), ["routes"])
+    assert result.exit_code == 0
+
+    lines = [line for line in result.output.splitlines() if line.strip()]
+
+    header = next(line for line in lines if line.startswith("Domain"))
+    assert "Endpoint" in header
+    assert "Methods" in header
+    assert "Rule" in header
+
+    assert any(
+        line.startswith("admin.test.local") and "admin_blueprint.home" in line
+        for line in lines
+    )
+    assert any(
+        line.startswith("test.test.local") and "test_subdomain_blueprint.home" in line
+        for line in lines
+    )
+    assert any(line.startswith("test.local") and "static" in line for line in lines)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(src/flask/cli\.py)' -m pytest --no-header -rA  -p no:cacheprovider tests/test_repro_agent_pallets__flask-5063.py
cat coverage.cover
git checkout 182ce3dd15dfa3537391c3efaf9c3ff407d134d4
git apply /root/pre_state.patch
