#!/usr/bin/env zsh
# Show power settings and assertions that mention Sleep.
# Usage: zsh examples/power-sleep-blockers.zsh
set -euo pipefail
source "${0:A:h}/lib/macctl-common.zsh"

section "Power settings"
macctl_run --format=yaml -- power settings describe

section "Scheduled power events"
macctl_run --table -- power schedule list

section "Assertions matching Sleep"
macctl_run --table -- power assertion list --filter='type~Sleep' --limit=20

macctl_summary
