#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 19fc6376ce67d01ca37a91ef2f55ef769f50513a >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 19fc6376ce67d01ca37a91ef2f55ef769f50513a
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/deletion.py b/django/db/models/deletion.py
--- a/django/db/models/deletion.py
+++ b/django/db/models/deletion.py
@@ -277,6 +277,7 @@ def delete(self):
             if self.can_fast_delete(instance):
                 with transaction.mark_for_rollback_on_error():
                     count = sql.DeleteQuery(model).delete_batch([instance.pk], self.using)
+                setattr(instance, model._meta.pk.attname, None)
                 return count, {model._meta.label: count}
 
         with transaction.atomic(using=self.using, savepoint=False):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-11179.py b/tests/test_repro_agent_django__django-11179.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-11179.py
@@ -0,0 +1,20 @@
+from django.contrib.sessions.models import Session
+from django.test import TestCase
+from django.utils import timezone
+
+
+class FastDeletePKClearingRegressionTests(TestCase):
+    def test_delete_clears_pk_for_fast_deleted_instance(self):
+        obj = Session.objects.create(
+            session_key="repro-fast-delete-pk-clear",
+            session_data="{}",
+            expire_date=timezone.now(),
+        )
+        original_pk = obj.pk
+
+        deleted, deleted_objects = obj.delete()
+
+        self.assertEqual(deleted, 1)
+        self.assertEqual(deleted_objects[Session._meta.label], 1)
+        self.assertFalse(Session.objects.filter(pk=original_pk).exists())
+        self.assertIsNone(obj.pk)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/deletion\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-11179
cat coverage.cover
git checkout 19fc6376ce67d01ca37a91ef2f55ef769f50513a
git apply /root/pre_state.patch
