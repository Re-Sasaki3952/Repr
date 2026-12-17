#!/usr/bin/env bash
# Run ReProAgent on every instance in ids.txt with N parallel workers.
# Each instance runs in its own process; instances with an existing
# outputs/<id>/test_case.jsonl (or a .done marker) are skipped, so the
# script can be restarted safely.
set -u
WORKERS=${WORKERS:-3}
RUNNER_DIR=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-/home/user/isenglab/reproagent}
LOGDIR=$RUNNER_DIR/logs
mkdir -p "$LOGDIR" "$RUNNER_DIR/state"

export LOCAL_REPOS_DIR=${LOCAL_REPOS_DIR:-/home/user/repos}
export EXTRA_CA_BUNDLE=${EXTRA_CA_BUNDLE:-/root/.ccr/ca-bundle.crt}
export OPENAI_API_KEY=${OPENAI_API_KEY:-sk-dummy}   # real key is injected by the egress proxy
export HF_HUB_DISABLE_XET=1
export NODE_EXTRA_CA_CERTS=${NODE_EXTRA_CA_CERTS:-$EXTRA_CA_BUNDLE}   # lets npx fetch the MCP server through the proxy

worker() {
  local w=$1
  local i=0
  while read -r id; do
    [ -z "$id" ] && continue
    if [ $((i % WORKERS)) -eq "$w" ]; then
      if [ -f "$REPO/outputs/$id/test_case.jsonl" ] || [ -f "$RUNNER_DIR/state/$id.done" ]; then
        echo "$(date -Is) skip $id" >> "$LOGDIR/worker$w.log"
      else
        echo "$(date -Is) start $id" >> "$LOGDIR/worker$w.log"
        (cd "$REPO" && timeout 3h uv run python -m src.main \
            --instance-ids "$id" --csv-filename "summary_worker$w.csv") \
            > "$LOGDIR/$id.log" 2>&1
        rc=$?
        echo "$rc" > "$RUNNER_DIR/state/$id.done"
        # Flag runs where the SequentialThinking MCP tool failed to load
        grep -q 'Error getting MCP tools' "$LOGDIR/$id.log" && echo "mcp_error" >> "$RUNNER_DIR/state/$id.done"
        echo "$(date -Is) end $id rc=$rc" >> "$LOGDIR/worker$w.log"
      fi
    fi
    i=$((i + 1))
  done < "$RUNNER_DIR/ids.txt"
  echo "$(date -Is) worker $w finished" >> "$LOGDIR/worker$w.log"
}

for w in $(seq 0 $((WORKERS - 1))); do
  worker "$w" &
done
wait
echo "$(date -Is) all workers finished" >> "$LOGDIR/all.log"
