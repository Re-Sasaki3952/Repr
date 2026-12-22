#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 7f9e4524d6b23424cf44fbe1bf1f4e70f6bb066e >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 7f9e4524d6b23424cf44fbe1bf1f4e70f6bb066e
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13551.py b/tests/test_repro_agent_django__django-13551.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13551.py
@@ -0,0 +1,25 @@
+from django.contrib.auth.models import User
+from django.contrib.auth.tokens import PasswordResetTokenGenerator
+from django.test import TestCase
+
+
+class PasswordResetTokenGeneratorRegressionTest(TestCase):
+    def test_password_reset_token_invalidated_when_user_email_changes(self):
+        """
+        A password reset token should become invalid if the user's email
+        changes after the token is issued.
+        """
+        user = User.objects.create_user(
+            username="tokentestuser",
+            email="foo@example.com",
+            password="testpw",
+        )
+        generator = PasswordResetTokenGenerator()
+        token = generator.make_token(user)
+
+        # Change only the email address; password and last_login remain unchanged.
+        user.email = "bar@example.com"
+        user.save(update_fields=["email"])
+        user.refresh_from_db()
+
+        self.assertFalse(generator.check_token(user, token))

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/contrib/auth/tokens\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13551
cat coverage.cover
git checkout 7f9e4524d6b23424cf44fbe1bf1f4e70f6bb066e
git apply /root/pre_state.patch
