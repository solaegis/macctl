# Exit codes and privileges

## Privileges

macctl never elevates by itself. Commands that need root (today only
`service daemon list`) fail with exit code 4 and a hint to re-run under `sudo`.
When run with `sudo`, `service agent describe` still targets the invoking
user's GUI session (via `SUDO_UID`). A persistent privileged helper is planned
for a later phase.

## Exit codes

| Code | Category |
|---|---|
| 0 | success |
| 2 | invalid argument (bad `--format`, `--filter`, property, or value) |
| 3 | not found (volume, service, configuration, path) |
| 4 | permission denied (re-run with `sudo`, or grant Full Disk Access for Focus) |
| 5 | backing tool missing or failed |
| 6 | backing tool output could not be parsed |
| 7 | configuration error |
| 64 | usage error from the argument parser |

Errors print as
`ERROR: (macctl.disk.volume.describe) [not-found] volume 'x' was not found`.

Scripts should branch on the numeric exit code rather than parsing a backing
tool's stderr. The [examples](examples.md) treat exit 3 and 4 as skips.
