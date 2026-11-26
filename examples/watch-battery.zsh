#!/usr/bin/env zsh
# Poll battery fields with --format=value(...). Ctrl-C to stop.
# Usage: zsh examples/watch-battery.zsh [interval-seconds]
set -euo pipefail
source "${0:A:h}/lib/macctl-common.zsh"

interval="${1:-5}"
if ! [[ ${interval} =~ ^[0-9]+$ ]] || (( interval < 1 )); then
  print -u2 "Usage: ${0:t} [interval-seconds]"
  exit 2
fi

section "Watching battery every ${interval}s (Ctrl-C to stop)"
print "Using: ${MACCTL}"

while true; do
  ts="$(date '+%H:%M:%S')"
  # value projection keeps a single-line stdout suitable for logging.
  if out="$("${MACCTL}" system battery describe --format='value(percent,state,time_remaining)' 2>/dev/null)"; then
    print "${ts}  ${out}"
  else
    rc=$?
    if (( rc == 3 || rc == 4 )); then
      print "${ts}  battery unavailable (exit ${rc})"
    else
      print -u2 "${ts}  battery describe failed (exit ${rc})"
      exit "${rc}"
    fi
  fi
  sleep "${interval}"
done
