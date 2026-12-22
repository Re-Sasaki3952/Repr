#!/usr/bin/env bash
# Free disk while src.swtbench.main runs (the harness only removes images at the end).
# Removing images during a build breaks it ("failed to export layer"), so this acts
# only when no build lock (locks/*.lck) is held, and pauses the harness meanwhile.
#   free < 28GB: unused exec.eval images older than 15 min (5 min if free < 15GB) + dangling images
#   still < 24GB: also exec.env images that no remaining exec.eval image is based on
RUNNER_DIR=/home/user/runner2
REPO=${REPO:-/home/user/isenglab/reproagent}
LOG=$RUNNER_DIR/logs/all.log
free_gb() { df -BG --output=avail / | tail -1 | tr -dc '0-9'; }
building() {
  local f
  for f in "$REPO"/locks/*.lck; do flock -n "$f" true || return 0; done
  return 1
}
old_unused() {  # $1: repository prefix
  local used now img d t z _
  local age=900; [ "$(free_gb)" -lt 15 ] && age=300
  used=$(docker ps -a --format '{{.Image}}' | sort -u); now=$(date +%s)
  docker images --format '{{.Repository}}:{{.Tag}} {{.CreatedAt}}' | grep "^$1" | while read -r img d t z _; do
    grep -qxF -e "$img" -e "${img%:latest}" <<< "$used" && continue
    [ $((now - $(date -d "$d $t $z" +%s))) -gt "$age" ] && echo "$img"
  done
}
pids=""
trap '[ -n "$pids" ] && kill -CONT $pids 2>/dev/null' EXIT
while true; do
  if [ "$(free_gb)" -lt 28 ] && ! building; then
    pids=$(pgrep -f 'python3 -m src.swtbench.main')
    [ -n "$pids" ] && kill -STOP $pids
    if ! building; then
      before=$(free_gb)
      old_unused exec.eval | xargs -r docker rmi -f >/dev/null 2>&1
      docker image prune -f >/dev/null 2>&1
      if [ "$(free_gb)" -lt 24 ]; then
        evals=$(docker images --format '{{.Repository}}' | grep '^exec.eval')
        old_unused exec.env | while read -r img; do
          h=${img#exec.env.x86_64.}; h=${h%:latest}
          grep -q "$h" <<< "$evals" || docker rmi -f "$img" >/dev/null 2>&1
        done
      fi
      echo "$(date -Is) eval cleanup ${before}G -> $(free_gb)G" >> "$LOG"
      wait_s=120
    else
      wait_s=10
    fi
    [ -n "$pids" ] && kill -CONT $pids; pids=""
    sleep "$wait_s"
  else
    sleep 15
  fi
done
