#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD ec13e801b820614ff374cb0046092caab8d67249 >> /root/pre_state.patch
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff ec13e801b820614ff374cb0046092caab8d67249
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/utils/numberformat.py b/django/utils/numberformat.py
--- a/django/utils/numberformat.py
+++ b/django/utils/numberformat.py
@@ -25,6 +25,8 @@ def format(
         module in locale.localeconv() LC_NUMERIC grouping (e.g. (3, 2, 0)).
     * thousand_sep: Thousand separator symbol (for example ",")
     """
+    if number is None or number == "":
+        return mark_safe(number)
     use_grouping = (
         use_l10n or (use_l10n is None and settings.USE_L10N)
     ) and settings.USE_THOUSAND_SEPARATOR

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-16046.py b/tests/test_repro_agent_django__django-16046.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-16046.py
@@ -0,0 +1,9 @@
+from django.test import SimpleTestCase
+from django.utils.numberformat import format as nformat
+
+
+class TestNumberFormat(SimpleTestCase):
+    def test_format_empty_string(self):
+        # Regression test for IndexError: string index out of range when the
+        # formatter receives an empty/null-like value.
+        self.assertEqual(nformat("", "."), "")

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/utils/numberformat\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-16046
cat coverage.cover
git checkout ec13e801b820614ff374cb0046092caab8d67249
git apply /root/pre_state.patch
