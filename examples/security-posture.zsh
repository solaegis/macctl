#!/usr/bin/env zsh
# Gatekeeper, FileVault, SIP, and a sample codesign / assess.
# Usage: zsh examples/security-posture.zsh [path-to-app]
set -euo pipefail
source "${0:A:h}/lib/macctl-common.zsh"

sample_app="${1:-/System/Applications/Calculator.app}"

section "Gatekeeper"
macctl_run --format=yaml -- security gatekeeper describe

section "FileVault"
macctl_run --format=yaml -- security filevault describe

section "System Integrity Protection"
macctl_run --format=yaml -- security sip describe

section "Code-signing identities"
macctl_run --table -- security identity list

section "Signature: ${sample_app}"
macctl_run --format=yaml -- security signature describe "${sample_app}"

section "Gatekeeper assess: ${sample_app}"
macctl_run --format=yaml -- security gatekeeper assess "${sample_app}"

macctl_summary
