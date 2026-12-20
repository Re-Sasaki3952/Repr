#!/usr/bin/env bash
# Generate ReProAgent reproduction tests for the instance ids in an ids file,
# with N parallel workers (one process per instance), on the cloud container.
#
#   run_parallel.sh <ids_file> <tag>
#
# Instances that already have outputs/<id> in the repo or a state/<id>.done marker
# are skipped, so the script can be re-run after an interruption
# (resume.sh drops the outputs of instances that were cut off).
set -u
IDS_FILE=$(readlink -f "$1"); TAG=$2
WORKERS=${WORKERS:-3}
RUNNER_DIR=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-/home/user/isenglab/reproagent}
LOGDIR=$RUNNER_DIR/logs
mkdir -p "$LOGDIR" "$RUNNER_DIR/state"

export REPRO_REASONING_EFFORT=${REPRO_REASONING_EFFORT:-medium}
export EXTRA_CA_BUNDLE=${EXTRA_CA_BUNDLE:-/root/.ccr/ca-bundle.crt}     # proxy CA for docker builds
export NODE_EXTRA_CA_CERTS=${NODE_EXTRA_CA_CERTS:-$EXTRA_CA_BUNDLE}      # npx (MCP server) through the proxy
export OPENAI_API_KEY=${OPENAI_API_KEY:-sk-dummy}                        # real key is injected by the proxy
export HF_HUB_DISABLE_XET=1

clean_old_eval_images() {
  # Remove per-instance eval images that no container uses and that are older
  # than 30 minutes (so an image another worker has just built is kept).
  local used now img created
  used=$(docker ps -a --format '{{.Image}}')
  now=$(date +%s)
  for img in $(docker images --format '{{.Repository}}:{{.Tag}}' | grep '^exec\.eval\.'); do
    echo "$used" | grep -qx "$img" && continue
    created=$(date -d "$(docker image inspect -f '{{.Created}}' "$img")" +%s 2>/dev/null) || continue
    [ $((now - created)) -gt 1800 ] && docker rmi "$img" >/dev/null 2>&1
  done
  # Env images (one per repo version, ~4GB each) are reused across instances; drop the
  # unused ones only when free disk gets low (they are rebuilt if needed again).
  if [ "$(df -BG --output=avail / | tail -1 | tr -dc '0-9')" -lt "${MIN_FREE_GB:-15}" ]; then
    for img in $(docker images --format '{{.Repository}}' | grep '^exec\.env\.'); do
      docker ps --format '{{.Image}}' | grep -q "^exec\.eval\.${img#exec.env.}\." && continue
      created=$(date -d "$(docker image inspect -f '{{.Created}}' "$img")" +%s 2>/dev/null) || continue
      [ $((now - created)) -gt 1800 ] && docker rmi "$img" >/dev/null 2>&1
    done
    echo "$(date -Is) low disk: pruned unused env images, free=$(df -BG --output=avail / | tail -1)" >> "$LOGDIR/all.log"
  fi
}

worker() {
  local w=$1 i=0 id rc
  while read -r id; do
    [ -z "$id" ] && continue
    if [ $((i % WORKERS)) -eq "$w" ]; then
      if [ -d "$REPO/outputs/$id" ] || [ -f "$RUNNER_DIR/state/$id.done" ]; then
        echo "$(date -Is) skip $id" >> "$LOGDIR/worker$w.log"
      else
        echo "$(date -Is) start $id" >> "$LOGDIR/worker$w.log"
        (cd "$REPO" && timeout 3h uv run python -m src.main \
            --instance-ids "$id" --csv-filename "${TAG}_w$w.csv") > "$LOGDIR/$id.log" 2>&1
        rc=$?
        echo "$rc" > "$RUNNER_DIR/state/$id.done"
        grep -q 'Error getting MCP tools' "$LOGDIR/$id.log" && echo "mcp_error" >> "$RUNNER_DIR/state/$id.done"
        grep -q 'with tree-sitter' "$LOGDIR/$id.log" && echo "tree_sitter_error" >> "$RUNNER_DIR/state/$id.done"
        echo "$(date -Is) end $id rc=$rc feedback=$(grep -ac 'Continuing test case generation from existing conversation' "$LOGDIR/$id.log")" >> "$LOGDIR/worker$w.log"
        clean_old_eval_images
      fi
    fi
    i=$((i + 1))
  done < "$IDS_FILE"
  echo "$(date -Is) worker $w finished" >> "$LOGDIR/worker$w.log"
}

if ! docker info >/dev/null 2>&1; then
  echo "$(date -Is) docker daemon is not running; run resume.sh" >> "$LOGDIR/all.log"; exit 1
fi
echo "$(date -Is) start $TAG ids=$IDS_FILE workers=$WORKERS effort=$REPRO_REASONING_EFFORT" >> "$LOGDIR/all.log"
for w in $(seq 0 $((WORKERS - 1))); do worker "$w" & done
wait
echo "$(date -Is) all workers finished $TAG" >> "$LOGDIR/all.log"
