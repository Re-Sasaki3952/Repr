#!/usr/bin/env bash
# After a container restart: start dockerd, drop outputs of instances that were
# cut off, then relaunch run_parallel.sh with the given ids file and tag.
#
#   resume.sh <ids_file> <tag>
set -u
RUNNER_DIR=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-/home/user/isenglab/reproagent}
cd "$RUNNER_DIR"

if ! docker info >/dev/null 2>&1; then
  nohup setsid dockerd > "$RUNNER_DIR/dockerd.log" 2>&1 < /dev/null &
  for _ in $(seq 1 30); do docker info >/dev/null 2>&1 && break; sleep 1; done
fi

if pgrep -f "run_parallel.sh" >/dev/null; then
  echo "run_parallel.sh is already running"; exit 0
fi
docker ps -aq --filter "name=exec.eval" | xargs -r docker rm -f >/dev/null
for id in $(grep -h ' start ' logs/worker*.log 2>/dev/null | awk '{print $3}'); do
  if [ ! -f "state/$id.done" ]; then
    echo "dropping interrupted $id"
    rm -rf "${REPO:?}/outputs/${id:?}" "logs/${id:?}.log"
  fi
done
nohup setsid ./run_parallel.sh "$1" "$2" > "logs_$2.out" 2>&1 < /dev/null &
echo "run_parallel.sh started ($2)"
