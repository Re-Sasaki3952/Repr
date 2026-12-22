#!/usr/bin/env bash
# Collect the results and logs of the 203-instance run into replication/cloud/main_medium
# (same layout as sympy_all_medium). Logs are gitignored, so add them with `git add -f`.
set -eu
R=/home/user/runner2; REPO=${REPO:-/home/user/isenglab/reproagent}; cd "$REPO"
M=ReProAgent_gpt-5.4-mini-medium; D=replication/cloud/main_medium; L=run_instance_swt_logs/main_eval
mkdir -p $D/{reports,progress,logs/agent}
cp $R/ids_main.txt outputs/main_eval.csv outputs/preds_main_eval.jsonl evaluation_results/$M.main_eval.json $D/
cp outputs/main_w?.csv $D/progress/
cp $R/logs/worker?.log $R/logs/all.log $D/logs/
for f in $R/eval_main2.log $R/eval_main_retry*.log $R/eval_main_final*.log; do [ -f "$f" ] && cp "$f" $D/logs/; done
while read -r id; do
  cp $R/logs/$id.log $D/logs/agent/ 2>/dev/null || echo "no agent log: $id"
  cp $L/$M/$id/report.json $D/reports/$id.json 2>/dev/null || echo "no report: $id"
  for p in pred_pre pred_post; do
    mkdir -p $D/logs/eval/$p/$id
    for f in eval.sh run_instance.log test_output.txt; do cp $L/${p}__$M/$id/$f $D/logs/eval/$p/$id/ 2>/dev/null || echo "no $p/$f: $id"; done
  done
done < $R/ids_main.txt
