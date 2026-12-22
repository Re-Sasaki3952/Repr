#!/bin/bash
set -uxo pipefail
source /opt/miniconda3/bin/activate
conda activate testbed
cd /testbed
git diff HEAD 3f140dde51c0fe6c350acb7727bbe489a99f0632 >> /root/pre_state.patch
sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen
export LANG=en_US.UTF-8
export LANGUAGE=en_US:en
export LC_ALL=en_US.UTF-8
git config --global --add safe.directory /testbed
cd /testbed
git status
git show
git diff 3f140dde51c0fe6c350acb7727bbe489a99f0632
source /opt/miniconda3/bin/activate
conda activate testbed
python -m pip install -e .
git apply -v - <<'EOF_114329324912'
diff --git a/django/db/models/fields/json.py b/django/db/models/fields/json.py
--- a/django/db/models/fields/json.py
+++ b/django/db/models/fields/json.py
@@ -366,14 +366,25 @@ def process_rhs(self, compiler, connection):
 class KeyTransformIsNull(lookups.IsNull):
     # key__isnull=False is the same as has_key='key'
     def as_oracle(self, compiler, connection):
+        sql, params = HasKey(
+            self.lhs.lhs,
+            self.lhs.key_name,
+        ).as_oracle(compiler, connection)
         if not self.rhs:
-            return HasKey(self.lhs.lhs, self.lhs.key_name).as_oracle(compiler, connection)
-        return super().as_sql(compiler, connection)
+            return sql, params
+        # Column doesn't have a key or IS NULL.
+        lhs, lhs_params, _ = self.lhs.preprocess_lhs(compiler, connection)
+        return '(NOT %s OR %s IS NULL)' % (sql, lhs), tuple(params) + tuple(lhs_params)
 
     def as_sqlite(self, compiler, connection):
+        template = 'JSON_TYPE(%s, %%s) IS NULL'
         if not self.rhs:
-            return HasKey(self.lhs.lhs, self.lhs.key_name).as_sqlite(compiler, connection)
-        return super().as_sql(compiler, connection)
+            template = 'JSON_TYPE(%s, %%s) IS NOT NULL'
+        return HasKey(self.lhs.lhs, self.lhs.key_name).as_sql(
+            compiler,
+            connection,
+            template=template,
+        )
 
 
 class KeyTransformIn(lookups.In):

EOF_114329324912
git apply -v - <<'EOF_114329324912'
diff --git a/tests/test_repro_agent_django__django-13757.py b/tests/test_repro_agent_django__django-13757.py
new file mode 100644
index 0000000..e69de29
--- /dev/null
+++ b/tests/test_repro_agent_django__django-13757.py
@@ -0,0 +1,57 @@
+from django.db import connection, models
+from django.test import TransactionTestCase, skipUnlessDBFeature
+
+
+@skipUnlessDBFeature("supports_json_field")
+class ReproKeyTransformIsNullRegression(TransactionTestCase):
+    available_apps = []
+
+    def test_key_transform_isnull_true_does_not_match_json_null(self):
+        class NullableJSONModel(models.Model):
+            value = models.JSONField(blank=True, null=True)
+
+            class Meta:
+                app_label = "repro"
+                db_table = "test_repro_nullable_jsonfield_13757"
+
+        with connection.schema_editor() as editor:
+            editor.create_model(NullableJSONModel)
+
+        try:
+            objs = [
+                NullableJSONModel.objects.create(value=value)
+                for value in [
+                    None,
+                    [],
+                    {},
+                    {"a": "b", "c": 14},
+                    {
+                        "a": "b",
+                        "c": 14,
+                        "d": ["e", {"f": "g"}],
+                        "h": True,
+                        "i": False,
+                        "j": None,
+                        "k": {"l": "m"},
+                        "n": [None],
+                        "o": '"quoted"',
+                        "p": 4.2,
+                    },
+                    [1, [2]],
+                    {"k": True, "l": False, "foo": "bax"},
+                    {
+                        "foo": "bar",
+                        "baz": {"a": "b", "c": "d"},
+                        "bar": ["foo", "bar"],
+                        "bax": {"foo": "bar"},
+                    },
+                ]
+            ]
+
+            self.assertSequenceEqual(
+                NullableJSONModel.objects.filter(value__j__isnull=True),
+                objs[:4] + objs[5:],
+            )
+        finally:
+            with connection.schema_editor() as editor:
+                editor.delete_model(NullableJSONModel)

EOF_114329324912
python3 /root/trace.py --count -C coverage.cover --include-pattern '/testbed/(django/db/models/fields/json\.py)' ./tests/runtests.py --verbosity 2 --settings=test_sqlite --parallel 1 test_repro_agent_django__django-13757
cat coverage.cover
git checkout 3f140dde51c0fe6c350acb7727bbe489a99f0632
git apply /root/pre_state.patch
