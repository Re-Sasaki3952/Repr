#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD f0adf3b9b7a19cdee05368ff0c0c2d087f011180 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff f0adf3b9b7a19cdee05368ff0c0c2d087f011180
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/utils/http.py b/django/utils/http.py
--- a/django/utils/http.py
+++ b/django/utils/http.py
@@ -176,10 +176,14 @@ def parse_http_date(date):
     try:
         year = int(m.group('year'))
         if year < 100:
-            if year < 70:
-                year += 2000
+            current_year = datetime.datetime.utcnow().year
+            current_century = current_year - (current_year % 100)
+            if year - (current_year % 100) > 50:
+                # year that appears to be more than 50 years in the future are
+                # interpreted as representing the past.
+                year += current_century - 100
             else:
-                year += 1900
+                year += current_century
         month = MONTHS.index(m.group('mon').lower()) + 1
         day = int(m.group('day'))
         hour = int(m.group('hour'))

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11848.py b/tests/test_repro_agent_django__django-11848.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11848.py
@@ -0,0 +1,13 @@
+import unittest
+from datetime import datetime
+
+from django.utils.http import parse_http_date
+
+
+class HttpDateProcessingTests(unittest.TestCase):
+    def test_parsing_rfc850_two_digit_year_uses_current_year_rule(self):
+        parsed = parse_http_date('Sunday, 06-Nov-70 08:49:37 GMT')
+        self.assertEqual(
+            datetime.utcfromtimestamp(parsed),
+            datetime(2070, 11, 6, 8, 49, 37),
+        )

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/utils/http\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11848
cat coverage.cover
git checkout f0adf3b9b7a19cdee05368ff0c0c2d087f011180
git apply /root/pre_state.patch
