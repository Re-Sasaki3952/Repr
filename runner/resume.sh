#!/usr/bin/env bash
# Resume the ReProAgent run after a container restart:
# start dockerd if needed, drop outputs of instances that were interrupted,
# then relaunch run_all.sh and the periodic sync loop (if not already running).
set -u
RUNNER_DIR=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-/home/user/isenglab/reproagent}
cd "$RUNNER_DIR"

if ! docker info >/dev/null 2>&1; then
  nohup setsid dockerd > "$RUNNER_DIR/dockerd.log" 2>&1 < /dev/null &
  for _ in $(seq 1 30); do docker info >/dev/null 2>&1 && break; sleep 1; done
fi

if ! pgrep -f "run_all.sh" >/dev/null; then
  docker ps -aq --filter "name=exec.eval" | xargs -r docker rm -f >/dev/null
  for id in $(grep -h ' start ' logs/worker*.log 2>/dev/null | awk '{print $3}'); do
    if [ ! -f "state/$id.done" ]; then
      echo "dropping interrupted $id"
      rm -rf "${REPO:?}/outputs/${id:?}" "logs/${id:?}.log"
    fi
  done
  nohup setsid ./run_all.sh > logs_run_all.out 2>&1 < /dev/null &
  echo "run_all.sh started"
fi

if ! pgrep -f "sync_results.sh" >/dev/null && ! pgrep -f "sleep 900" >/dev/null; then
  nohup setsid bash -c 'while true; do sleep 900; ./sync_results.sh >> sync.log 2>&1; done' > /dev/null 2>&1 < /dev/null &
  echo "sync loop started"
fi
