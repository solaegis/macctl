#!/usr/bin/env zsh
# Demonstrate the scripting contract: JSON on stdout, messages on stderr.
# Usage: zsh examples/json-jq-pipelines.zsh
set -euo pipefail
source "${0:A:h}/lib/macctl-common.zsh"
require_cmd jq

section "OS product version via jq"
macctl_capture --json -- system os describe
print -r -- "${REPLY}" | jq -r '"\(.product_name // .name // "macOS") \(.product_version // .version // "?")"'

section "Mounted volume names"
macctl_capture --json -- disk volume list --filter='mounted=true'
print -r -- "${REPLY}" | jq -r '
  if type == "array" then .[] else . end
  | .name // .identifier // empty
'

section "Network service names"
macctl_capture --json -- network service list
print -r -- "${REPLY}" | jq -r '
  if type == "array" then .[] else . end
  | .name // .identifier // empty
'

macctl_summary
