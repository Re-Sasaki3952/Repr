#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD e4bd3bd3ddd42c6642ff779a4f7381f219655c2c >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff e4bd3bd3ddd42c6642ff779a4f7381f219655c2c
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .[test]
git apply -v - <<'EOF_114329324912'
diff --git a/sphinx/domains/std.py b/sphinx/domains/std.py
--- a/sphinx/domains/std.py
+++ b/sphinx/domains/std.py
@@ -43,7 +43,7 @@
 
 
 # RE for option descriptions
-option_desc_re = re.compile(r'((?:/|--|-|\+)?[^\s=[]+)(=?\s*.*)')
+option_desc_re = re.compile(r'((?:/|--|-|\+)?[^\s=]+)(=?\s*.*)')
 # RE for grammar tokens
 token_re = re.compile(r'`(\w+)`', re.U)
 
@@ -197,6 +197,11 @@ def handle_signature(self, sig: str, signode: desc_signature) -> str:
                                location=signode)
                 continue
             optname, args = m.groups()
+            if optname.endswith('[') and args.endswith(']'):
+                # optional value surrounded by brackets (ex. foo[=bar])
+                optname = optname[:-1]
+                args = '[' + args
+
             if count:
                 signode += addnodes.desc_addname(', ', ', ')
             signode += addnodes.desc_name(optname, optname)

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_sphinx-doc__sphinx-8506.py b/tests/test_repro_agent_sphinx-doc__sphinx-8506.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_sphinx-doc__sphinx-8506.py
@@ -0,0 +1,18 @@
+def test_option_directive_accepts_bracketed_syntax(app, warning):
+    from sphinx.testing import restructuredtext
+
+    text = (
+        ".. program:: qemu\n"
+        "\n"
+        ".. option:: [enable=]PATTERN\n"
+        "\n"
+        "   Immediately enable events matching *PATTERN*\n"
+    )
+
+    restructuredtext.parse(app, text)
+
+    # Correct behavior: accept bracketed option syntax verbatim, without warning.
+    assert warning.getvalue() == ""
+
+    std = app.env.get_domain("std")
+    assert ("qemu", "[enable=]PATTERN") in std.progoptions

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(sphinx/domains/std\.py)' -m tox -epy39 -v -- tests/test_repro_agent_sphinx-doc__sphinx-8506.py
cat coverage.cover
git checkout e4bd3bd3ddd42c6642ff779a4f7381f219655c2c
git apply /root/pre_state.patch
