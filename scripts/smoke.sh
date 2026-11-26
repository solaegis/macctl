#!/usr/bin/env bash
# Run every read-only macctl command against the current Mac and report
# which ones fail. Usage: scripts/smoke.sh [path/to/macctl]
set -uo pipefail

bin="${1:-macctl}"
failures=0

run() {
  "$bin" "$@" --format=json >/dev/null 2>"${TMPDIR:-/tmp}/macctl-smoke.err"
  local status=$?
  if [[ $status -eq 0 ]]; then
    printf 'ok    %s\n' "$*"
  elif [[ $status -eq 3 ]]; then
    # not-found: hardware such as Wi-Fi or a battery is absent on this machine.
    printf 'skip  %s: %s\n' "$*" "$(tr '\n' ' ' < "${TMPDIR:-/tmp}/macctl-smoke.err")"
  elif [[ $status -eq 4 ]]; then
    # permission-denied: Focus DB may need Full Disk Access; daemon list needs root.
    printf 'skip  %s: %s\n' "$*" "$(tr '\n' ' ' < "${TMPDIR:-/tmp}/macctl-smoke.err")"
  else
    printf 'FAIL  %s: %s\n' "$*" "$(tr '\n' ' ' < "${TMPDIR:-/tmp}/macctl-smoke.err")"
    failures=$((failures + 1))
  fi
}

run system os describe
run system hardware describe
run system kernel describe
run system kernel list --limit=5
run system battery describe
run disk volume list
run disk volume describe /
run disk container list
run disk image list
run power settings describe
run power schedule list
run power assertion list
run network service list
run network dns list
run network reachability describe 127.0.0.1
run network wifi describe
run service agent list --limit=5
run service agent describe com.apple.Finder
run security gatekeeper describe
run security gatekeeper assess /System/Applications/Calculator.app
run security signature describe /System/Applications/Calculator.app
run security filevault describe
run security sip describe
run security identity list
run focus mode list
run focus status describe
run focus stack list
run focus shortcut list
run info

echo
if [[ $failures -gt 0 ]]; then
  echo "$failures command(s) failed"
  exit 1
fi
echo "all commands succeeded"
