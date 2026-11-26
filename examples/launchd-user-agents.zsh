#!/usr/bin/env zsh
# Inspect user launch agents with filters and limits.
# Usage: zsh examples/launchd-user-agents.zsh [filter-substring]
set -euo pipefail
source "${0:A:h}/lib/macctl-common.zsh"

filter_term="${1:-com.apple}"

section "User agents (limit 15, filter label:${filter_term})"
macctl_run --table -- service agent list \
  --filter="label:${filter_term}" --limit=15

section "Finder agent (if present)"
macctl_run --format=yaml -- service agent describe com.apple.Finder

macctl_summary
