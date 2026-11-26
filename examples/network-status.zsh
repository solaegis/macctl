#!/usr/bin/env zsh
# Snapshot network services, DNS, reachability, and Wi-Fi (if present).
# Usage: zsh examples/network-status.zsh
set -euo pipefail
source "${0:A:h}/lib/macctl-common.zsh"

section "Network services"
macctl_run --table -- network service list

section "DNS resolvers"
macctl_run --table -- network dns list

section "Reachability (loopback)"
macctl_run --format=yaml -- network reachability describe 127.0.0.1

section "Wi-Fi"
# Exit 3 (no Wi-Fi hardware) is treated as a skip by macctl_run.
macctl_run --format=yaml -- network wifi describe
macctl_run --table -- network wifi list

macctl_summary
