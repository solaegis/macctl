# Examples

Runnable zsh scripts live in the repository under
[`examples/`](https://github.com/solaegis/macctl/tree/main/examples).
Each script sources a small helper library for binary discovery and exit-code
handling (exit 3 and 4 are skips).

## Prerequisites

- `macctl` on `PATH`, or a local build (helpers prefer `.build/debug`,
  `.build/release`, then `dist/`)
- Optional: `MACCTL=/path/to/macctl`
- `jq` for the JSON pipeline example only

## Gallery

| Script | Demonstrates |
|---|---|
| [system-inventory.zsh](https://github.com/solaegis/macctl/blob/main/examples/system-inventory.zsh) | OS, hardware, battery, kernel sample |
| [disk-mounted-volumes.zsh](https://github.com/solaegis/macctl/blob/main/examples/disk-mounted-volumes.zsh) | Filtered APFS volumes + table projection |
| [power-sleep-blockers.zsh](https://github.com/solaegis/macctl/blob/main/examples/power-sleep-blockers.zsh) | Power settings and Sleep assertions |
| [network-status.zsh](https://github.com/solaegis/macctl/blob/main/examples/network-status.zsh) | Services, DNS, reachability, Wi-Fi |
| [launchd-user-agents.zsh](https://github.com/solaegis/macctl/blob/main/examples/launchd-user-agents.zsh) | User agents with `--filter` / `--limit` |
| [security-posture.zsh](https://github.com/solaegis/macctl/blob/main/examples/security-posture.zsh) | Gatekeeper, FileVault, SIP, assess |
| [focus-dry-run.zsh](https://github.com/solaegis/macctl/blob/main/examples/focus-dry-run.zsh) | Focus status and activate `--dry-run` |
| [json-jq-pipelines.zsh](https://github.com/solaegis/macctl/blob/main/examples/json-jq-pipelines.zsh) | `--format=json` piped to `jq` |
| [watch-battery.zsh](https://github.com/solaegis/macctl/blob/main/examples/watch-battery.zsh) | Periodic `--format=value(...)` poll |

## Run locally

```zsh
# from the repository root
zsh examples/disk-mounted-volumes.zsh
zsh examples/json-jq-pipelines.zsh
MACCTL=.build/debug/macctl zsh examples/system-inventory.zsh
```

See the full [examples README](https://github.com/solaegis/macctl/blob/main/examples/README.md)
for exit-code conventions and Focus `--live` opt-in.
