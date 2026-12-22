#!/usr/bin/env bash
# Look for API keys, tokens and proxy credentials; prints file names and counts only.
grep -rIlaE 'sk-(proj|svcacct|admin|ant|live)-[A-Za-z0-9_-]{16,}|sk-[A-Za-z0-9]{32,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_|hf_[A-Za-z]{30,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY|https?://[^/ :"@]+:[^/ "@]+@|[Bb]earer [A-Za-z0-9._-]{20,}|Proxy-Authorization|xox[bp]-' "$1" | while read -r f; do echo "$f"; done
