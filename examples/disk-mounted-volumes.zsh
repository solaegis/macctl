#!/usr/bin/env zsh
# List mounted APFS volumes with a compact table projection.
# Usage: zsh examples/disk-mounted-volumes.zsh
set -euo pipefail
source "${0:A:h}/lib/macctl-common.zsh"

section "Mounted APFS volumes"
macctl_run --format='table(identifier,name,mount_point)' -- \
  disk volume list --filter='kind=apfs-volume mounted=true'

section "Root volume detail"
macctl_run --format=yaml -- disk volume describe /

section "APFS containers"
macctl_run --table -- disk container list

macctl_summary
