#!/usr/bin/env bash
# Every 5 minutes, when free disk is below MIN_FREE_GB, remove dangling (untagged)
# images that no container uses. Rebuilt matplotlib images (10-14GB each) leave
# their previous copies dangling, and run_parallel.sh only prunes tagged images.
while true; do
  if [ "$(df -BG --output=avail / | tail -1 | tr -dc '0-9')" -lt "${MIN_FREE_GB:-25}" ]; then
    r=$(docker image prune -f 2>&1 | tail -1)
    echo "$(date -Is) prune dangling: $r, free=$(df -BG --output=avail / | tail -1 | tr -d ' ')" >> logs/all.log
  fi
  sleep 300
done
