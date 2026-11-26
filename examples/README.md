# macctl examples

Runnable zsh scripts that show how to drive `macctl` from automation. Each
script sources [`lib/macctl-common.zsh`](lib/macctl-common.zsh) for binary
discovery and exit-code handling.

## Prerequisites

- macOS with `macctl` on `PATH`, or a local build (the helpers look under
  `.build/debug`, `.build/release`, and `dist/`)
- Optional override: `MACCTL=/path/to/macctl`
- `jq` for [`json-jq-pipelines.zsh`](json-jq-pipelines.zsh) only

## Exit codes

Scripts treat macctl exit **3** (not-found) and **4** (permission-denied) as
skips, matching [`scripts/smoke.sh`](../scripts/smoke.sh). Other non-zero
exits fail the example.

## Scripts

| Script | What it demonstrates |
|---|---|
| [`system-inventory.zsh`](system-inventory.zsh) | OS, hardware, battery, and kernel summary |
| [`disk-mounted-volumes.zsh`](disk-mounted-volumes.zsh) | Filtered APFS volumes with a table projection |
| [`power-sleep-blockers.zsh`](power-sleep-blockers.zsh) | Power assertions related to Sleep |
| [`network-status.zsh`](network-status.zsh) | Services, DNS, reachability, and Wi-Fi |
| [`launchd-user-agents.zsh`](launchd-user-agents.zsh) | User launch agents with `--limit` / `--filter` |
| [`security-posture.zsh`](security-posture.zsh) | Gatekeeper, FileVault, SIP, and a sample assess |
| [`focus-dry-run.zsh`](focus-dry-run.zsh) | Focus status and activate `--dry-run` (safe by default) |
| [`json-jq-pipelines.zsh`](json-jq-pipelines.zsh) | `--format=json` piped to `jq` |
| [`watch-battery.zsh`](watch-battery.zsh) | Periodic battery poll with `--format=value(...)` |

## How to run

```zsh
# from the repo root
zsh examples/disk-mounted-volumes.zsh
zsh examples/json-jq-pipelines.zsh

# against a specific binary
MACCTL=.build/debug/macctl zsh examples/system-inventory.zsh
```

Focus example only prints the intended Shortcuts command unless you pass
`--live` (see the script header).
