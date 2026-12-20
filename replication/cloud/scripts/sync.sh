#!/usr/bin/env bash
# Push generated-test CSVs and progress logs of a run to the claude/cloud-run branch,
# so they survive if the container is reclaimed.
#
#   sync.sh <tag>
set -u
TAG=$1
RUNNER_DIR=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-/home/user/isenglab/reproagent}
DEST=replication/cloud/${TAG}_medium/progress
cd "$REPO" || exit 1
mkdir -p "$DEST"
cp outputs/${TAG}_w*.csv "$DEST"/ 2>/dev/null
cp "$RUNNER_DIR"/logs/worker*.log "$RUNNER_DIR"/logs/all.log "$DEST"/ 2>/dev/null
git add "$DEST"
if ! git diff --cached --quiet; then
  git commit -q -m "Sync cloud run progress ($TAG: $(ls "$RUNNER_DIR"/state | wc -l) done)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01EseLP45wf94y514iQdFC5i"
  for n in 1 2 3 4; do git push -q origin claude/cloud-run && break; sleep $((2 ** n)); done
fi
echo "$(date -Is) synced $TAG"
