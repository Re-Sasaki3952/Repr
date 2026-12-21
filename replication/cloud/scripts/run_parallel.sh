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

export MPL_DOWNLOAD_CACHE=${MPL_DOWNLOAD_CACHE:-/home/user/runner2/mpl-cache}   # freetype tarball for matplotlib builds (sha256-named)
export REPRO_REASONING_EFFORT=${REPRO_REASONING_EFFORT:-medium}
export EXTRA_CA_BUNDLE=${EXTRA_CA_BUNDLE:-/root/.ccr/ca-bundle.crt}     # proxy CA for docker builds
export NODE_EXTRA_CA_CERTS=${NODE_EXTRA_CA_CERTS:-$EXTRA_CA_BUNDLE}      # npx (MCP server) through the proxy
export OPENAI_API_KEY=${OPENAI_API_KEY:-sk-dummy}                        # real key is injected by the proxy
export HF_HUB_DISABLE_XET=1
export REPRO_COMPAT_ENVS=${REPRO_COMPAT_ENVS:-047fc5e6316acbe3027f27,fc8235bb41fea90b41065e}   # sklearn/pylint envs hit qt-main / pip>=25.3 drift

clean_old_eval_images() {
  # Remove per-instance eval images that no container uses and that are older
  # than 30 minutes (so an image another worker has just built is kept).
  local used now img created
  used=$(docker ps -a --format '{{.Image}}')
  now=$(date +%s)
  for img in $(docker images --format '{{.Repository}}:{{.Tag}}' | grep '^exec\.eval\.'); do
    echo "$used" | grep -qx "$img" && continue
    created=$(date -d "$(docker image inspect -f '{{.Created}}' "$img")" +%s 2>/dev/null) || continue
    [ $((now - created)) -gt 600 ] && docker rmi "$img" >/dev/null 2>&1
  done
  # Env images (one per repo version, ~4GB each) are reused across instances; drop the
  # unused ones only when free disk gets low (they are rebuilt if needed again).
  if [ "$(df -BG --output=avail / | tail -1 | tr -dc '0-9')" -lt "${MIN_FREE_GB:-25}" ]; then
    for img in $(docker images --format '{{.Repository}}' | grep '^exec\.env\.'); do
      docker ps --format '{{.Image}}' | grep -q "^exec\.eval\.${img#exec.env.}\." && continue
      created=$(date -d "$(docker image inspect -f '{{.Created}}' "$img")" +%s 2>/dev/null) || continue
      [ $((now - created)) -gt 600 ] && docker rmi "$img" >/dev/null 2>&1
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
        while [ "$(df -BG --output=avail / | tail -1 | tr -dc '0-9')" -lt "${MIN_START_GB:-12}" ]; do
          clean_old_eval_images; sleep 60
        done
        for attempt in 1 2 3; do
          echo "$(date -Is) start $id (attempt $attempt)" >> "$LOGDIR/worker$w.log"
          (cd "$REPO" && timeout 3h uv run python -m src.main \
              --instance-ids "$id" --csv-filename "${TAG}_w$w.csv") > "$LOGDIR/$id.log" 2>&1
          rc=$?
          # env image builds of parallel workers can run out of memory (exit 137); the
          # image usually exists once the other build finishes, so wait and retry
          grep -qE 'Docker image build failed' "$LOGDIR/$id.log" || break
          [ "$attempt" -lt 3 ] && { echo "$(date -Is) retry $id after build failure" >> "$LOGDIR/worker$w.log"; sleep $((RANDOM % 120 + 120)); }
        done
        if grep -qE 'Docker image build failed|No space left on device' "$LOGDIR/$id.log"; then
          # not a real result: leave it without a done marker so resume.sh retries it
          echo "$(date -Is) build_failed $id (free=$(df -BG --output=avail / | tail -1 | tr -d ' '))" >> "$LOGDIR/worker$w.log"
          mv "$LOGDIR/$id.log" "$LOGDIR/$id.build_failed.log"
          clean_old_eval_images
          i=$((i + 1)); continue
        fi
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
