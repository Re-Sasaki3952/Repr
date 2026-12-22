#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 182cc539b8154c0710fcea7e522267e42eba8899 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 182cc539b8154c0710fcea7e522267e42eba8899
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/pylint/checkers/misc.py b/pylint/checkers/misc.py
--- a/pylint/checkers/misc.py
+++ b/pylint/checkers/misc.py
@@ -121,9 +121,9 @@ def open(self):
 
         notes = "|".join(re.escape(note) for note in self.config.notes)
         if self.config.notes_rgx:
-            regex_string = rf"#\s*({notes}|{self.config.notes_rgx})\b"
+            regex_string = rf"#\s*({notes}|{self.config.notes_rgx})(?=(:|\s|\Z))"
         else:
-            regex_string = rf"#\s*({notes})\b"
+            regex_string = rf"#\s*({notes})(?=(:|\s|\Z))"
 
         self._fixme_pattern = re.compile(regex_string, re.I)
 

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_pylint-dev__pylint-5859.py b/tests/test_repro_agent_pylint-dev__pylint-5859.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_pylint-dev__pylint-5859.py
@@ -0,0 +1,15 @@
+from pylint.checkers import misc
+from pylint.testutils import CheckerTestCase, MessageTest, _tokenize_str, set_config
+
+
+class TestFixme(CheckerTestCase):
+    CHECKER_CLASS = misc.EncodingChecker
+
+    @set_config(notes=["YES", "???"])
+    def test_custom_notes_accept_punctuation_only_tag(self) -> None:
+        code = "# YES: yes\n# ???: no\n"
+        with self.assertAddsMessages(
+            MessageTest(msg_id="fixme", line=1, args="YES: yes", col_offset=1),
+            MessageTest(msg_id="fixme", line=2, args="???: no", col_offset=1),
+        ):
+            self.checker.process_tokens(_tokenize_str(code))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(pylint/checkers/misc\.py)' -m pytest --no-header -rA  -p no:cacheprovider tests/test_repro_agent_pylint-dev__pylint-5859.py
cat coverage.cover
git checkout 182cc539b8154c0710fcea7e522267e42eba8899
git apply /root/pre_state.patch
