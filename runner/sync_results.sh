#!/usr/bin/env bash
# Copy finished ReProAgent outputs into the results repo and push them.
# Conversations are stored as a gzipped tarball per instance to keep the repo small.
set -u
RUNNER_DIR=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-/home/user/isenglab/reproagent}
RESULTS_REPO=${RESULTS_REPO:-/home/user/repr}
BRANCH=${BRANCH:-results/gpt-5.4-mini-swt-lite}
DEST=$RESULTS_REPO/outputs_gpt_5_4_mini_lite

cd "$RESULTS_REPO" || exit 1
git checkout -q "$BRANCH" 2>/dev/null || git checkout -q --orphan "$BRANCH"
mkdir -p "$DEST" "$RESULTS_REPO/runner"

for f in "$RUNNER_DIR"/state/*.done; do
  [ -e "$f" ] || continue
  id=$(basename "$f" .done)
  src=$REPO/outputs/$id
  [ -d "$src" ] || continue
  [ -f "$DEST/$id/.synced" ] && continue
  mkdir -p "$DEST/$id"
  (cd "$src" && find . -path ./conversations -prune -o -type f -print | cpio -pdm --quiet "$DEST/$id")
  [ -d "$src/conversations" ] && tar -czf "$DEST/$id/conversations.tar.gz" -C "$src" conversations
  cp "$f" "$DEST/$id/exit_code"
  touch "$DEST/$id/.synced"
done

cp "$REPO"/outputs/summary_*.csv "$DEST"/ 2>/dev/null
cp "$RUNNER_DIR"/*.sh "$RUNNER_DIR"/ids.txt "$RESULTS_REPO/runner/"
mkdir -p "$RESULTS_REPO/runner/logs"
cp "$RUNNER_DIR"/logs/worker*.log "$RESULTS_REPO/runner/logs/" 2>/dev/null

git add -A
if ! git diff --cached --quiet; then
  done_n=$(ls "$RUNNER_DIR"/state/*.done 2>/dev/null | wc -l)
  git commit -q -m "Sync ReProAgent gpt-5.4-mini SWT-bench Lite results ($done_n/$(wc -l < "$RUNNER_DIR/ids.txt") done)

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01EseLP45wf94y514iQdFC5i"
  for n in 1 2 3 4; do
    git -c push.negotiate=true push -q -u origin "$BRANCH" && break
    sleep $((2 ** n))
  done
fi
echo "$(date -Is) synced"
