#!/usr/bin/env zsh
# Inspect Focus state. Activation uses --dry-run unless --live is passed.
# Usage: zsh examples/focus-dry-run.zsh [--live] [mode-identifier]
set -euo pipefail
source "${0:A:h}/lib/macctl-common.zsh"

live=0
mode=""
for arg in "$@"; do
  case "${arg}" in
    --live) live=1 ;;
    *) mode="${arg}" ;;
  esac
done

section "Focus shortcuts map"
macctl_run --table -- focus shortcut list

section "Focus status"
macctl_run --format=yaml -- focus status describe

section "Focus modes"
macctl_run --table -- focus mode list

section "Focus restore stack"
macctl_run --table -- focus stack list

if [[ -z ${mode} ]]; then
  macctl_capture --json -- focus mode list --limit=1 || true
  if [[ -n ${REPLY} ]] && (( $+commands[jq] )); then
    mode="$(print -r -- "${REPLY}" | jq -r 'if type=="array" then .[0].mode_identifier // empty else .mode_identifier // empty end' 2>/dev/null || true)"
  fi
fi

if [[ -n ${mode} ]]; then
  if (( live )); then
    section "Activate ${mode} (LIVE)"
    macctl_run --raw -- focus mode activate "${mode}"
  else
    section "Activate ${mode} (dry-run)"
    # Exit 7 (config-error) means no shortcut UUID is mapped yet; that is
    # expected before Focus setup and should not fail the example gallery.
    local rc=0
    "${MACCTL}" focus mode activate "${mode}" --dry-run --format=yaml || rc=$?
    if (( rc == 0 )); then
      :
    elif (( rc == 7 )); then
      print -u2 "skip  focus mode activate: no shortcut mapped for '${mode}'"
      print -u2 "      map one with: macctl focus shortcut set ${mode} <uuid>"
      _MACCTL_SKIPPED=$(( _MACCTL_SKIPPED + 1 ))
    elif (( rc == 3 || rc == 4 )); then
      print -u2 "skip  focus mode activate (exit ${rc})"
      _MACCTL_SKIPPED=$(( _MACCTL_SKIPPED + 1 ))
    else
      print -u2 "FAIL  focus mode activate (exit ${rc})"
      _MACCTL_FAILED=$(( _MACCTL_FAILED + 1 ))
    fi
  fi
else
  print "No Focus mode identifier available; pass one explicitly or configure shortcuts."
fi

macctl_summary
