#!/usr/bin/env zsh
# Summarize OS, hardware, battery, and a few kernel settings.
# Usage: zsh examples/system-inventory.zsh
set -euo pipefail
source "${0:A:h}/lib/macctl-common.zsh"

section "Operating system"
macctl_run --format=yaml -- system os describe

section "Hardware"
macctl_run --format=yaml -- system hardware describe

section "Battery"
macctl_run --format=yaml -- system battery describe

section "Kernel (sample)"
macctl_run --table -- system kernel list --limit=8

macctl_summary
