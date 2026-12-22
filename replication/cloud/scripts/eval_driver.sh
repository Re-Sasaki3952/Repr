#!/usr/bin/env bash
# Wait for the running evaluation, then re-run it (existing test outputs are reused)
# while "Instances with errors" is not 0, up to 4 more passes.
#   eval_driver.sh <tag> <run_id> <current_log>
cd /home/user/runner2
TAG=$1; RUN_ID=$2; log=$3
for pass in 1 2 3 4 5; do
  while pgrep -f 'python3 -m src.swtbench.main' >/dev/null || pgrep -f evaluate.sh >/dev/null; do sleep 20; done
  n=$(grep -aoE "Instances with errors: *[0-9]+" "$log" | tail -1 | grep -oE "[0-9]+$"); n=${n:-unknown}
  if [ "$n" = 0 ]; then echo "$(date -Is) evaluation complete ($log)" >> logs/all.log; exit 0; fi
  [ "$pass" -eq 5 ] && break
  echo "$(date -Is) evaluation pass ended with $n errors ($log); re-running" >> logs/all.log
  log=eval_main_retry$pass.log
  ./evaluate.sh "$TAG" "$RUN_ID" > "$log" 2>&1 < /dev/null
done
echo "$(date -Is) evaluation still has errors after retries ($log)" >> logs/all.log
