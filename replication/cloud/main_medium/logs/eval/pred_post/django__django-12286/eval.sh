#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 979f61abd322507aafced9627702362e541ec34e >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 979f61abd322507aafced9627702362e541ec34e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/core/checks/translation.py b/django/core/checks/translation.py
--- a/django/core/checks/translation.py
+++ b/django/core/checks/translation.py
@@ -1,4 +1,5 @@
 from django.conf import settings
+from django.utils.translation import get_supported_language_variant
 from django.utils.translation.trans_real import language_code_re
 
 from . import Error, Tags, register
@@ -55,7 +56,9 @@ def check_setting_languages_bidi(app_configs, **kwargs):
 @register(Tags.translation)
 def check_language_settings_consistent(app_configs, **kwargs):
     """Error if language settings are not consistent with each other."""
-    available_tags = {i for i, _ in settings.LANGUAGES} | {'en-us'}
-    if settings.LANGUAGE_CODE not in available_tags:
+    try:
+        get_supported_language_variant(settings.LANGUAGE_CODE)
+    except LookupError:
         return [E004]
-    return []
+    else:
+        return []

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-12286.py b/tests/test_repro_agent_django__django-12286.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-12286.py
@@ -0,0 +1,94 @@
+from django.core.checks import Error
+from django.core.checks.translation import (
+    check_language_settings_consistent, check_setting_language_code,
+    check_setting_languages, check_setting_languages_bidi,
+)
+from django.test import SimpleTestCase
+
+
+class TranslationCheckTests(SimpleTestCase):
+
+    def setUp(self):
+        self.valid_tags = (
+            'en',              # language
+            'mas',             # language
+            'sgn-ase',         # language+extlang
+            'fr-CA',           # language+region
+            'es-419',          # language+region
+            'zh-Hans',         # language+script
+            'ca-ES-valencia',  # language+region+variant
+            # FIXME: The following should be invalid:
+            'sr@latin',        # language+script
+        )
+        self.invalid_tags = (
+            None,              # invalid type: None.
+            123,               # invalid type: int.
+            b'en',             # invalid type: bytes.
+            'eü',              # non-latin characters.
+            'en_US',           # locale format.
+            'en--us',          # empty subtag.
+            '-en',             # leading separator.
+            'en-',             # trailing separator.
+            'en-US.UTF-8',     # language tag w/ locale encoding.
+            'en_US.UTF-8',     # locale format - language w/ region and encoding.
+            'ca_ES@valencia',  # locale format - language w/ region and variant.
+            # FIXME: The following should be invalid:
+            # 'sr@latin',      # locale instead of language tag.
+        )
+
+    def test_valid_language_code(self):
+        for tag in self.valid_tags:
+            with self.subTest(tag), self.settings(LANGUAGE_CODE=tag):
+                self.assertEqual(check_setting_language_code(None), [])
+
+    def test_invalid_language_code(self):
+        msg = 'You have provided an invalid value for the LANGUAGE_CODE setting: %r.'
+        for tag in self.invalid_tags:
+            with self.subTest(tag), self.settings(LANGUAGE_CODE=tag):
+                self.assertEqual(check_setting_language_code(None), [
+                    Error(msg % tag, id='translation.E001'),
+                ])
+
+    def test_valid_languages(self):
+        for tag in self.valid_tags:
+            with self.subTest(tag), self.settings(LANGUAGES=[(tag, tag)]):
+                self.assertEqual(check_setting_languages(None), [])
+
+    def test_invalid_languages(self):
+        msg = 'You have provided an invalid language code in the LANGUAGES setting: %r.'
+        for tag in self.invalid_tags:
+            with self.subTest(tag), self.settings(LANGUAGES=[(tag, tag)]):
+                self.assertEqual(check_setting_languages(None), [
+                    Error(msg % tag, id='translation.E002'),
+                ])
+
+    def test_valid_languages_bidi(self):
+        for tag in self.valid_tags:
+            with self.subTest(tag), self.settings(LANGUAGES_BIDI=[tag]):
+                self.assertEqual(check_setting_languages_bidi(None), [])
+
+    def test_invalid_languages_bidi(self):
+        msg = 'You have provided an invalid language code in the LANGUAGES_BIDI setting: %r.'
+        for tag in self.invalid_tags:
+            with self.subTest(tag), self.settings(LANGUAGES_BIDI=[tag]):
+                self.assertEqual(check_setting_languages_bidi(None), [
+                    Error(msg % tag, id='translation.E003'),
+                ])
+
+    def test_inconsistent_language_settings(self):
+        msg = (
+            'You have provided a value for the LANGUAGE_CODE setting that is '
+            'not in the LANGUAGES setting.'
+        )
+        with self.settings(LANGUAGE_CODE='fr', LANGUAGES=[('en', 'English')]):
+            self.assertEqual(check_language_settings_consistent(None), [
+                Error(msg, id='translation.E004'),
+            ])
+
+    def test_sublanguage_language_code_is_accepted_when_base_language_exists(self):
+        """
+        LANGUAGE_CODE should be considered valid when it is a sublanguage and
+        its base language is present in LANGUAGES.
+        """
+        with self.settings(LANGUAGE_CODE='de-at', LANGUAGES=[('de', 'German')]):
+            self.assertEqual(check_language_settings_consistent(None), [])

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/core/checks/translation\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-12286
cat coverage.cover
git checkout 979f61abd322507aafced9627702362e541ec34e
git apply /root/pre_state.patch
