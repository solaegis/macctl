# Changelog

## 0.1.0 (unreleased)

First release: read-only surface.

- Command grammar `macctl GROUP RESOURCE VERB` with gcloud-style errors and
  categorized exit codes.
- Global `--format` (json, yaml, table, value, with projections), `--filter`,
  `--limit`, `--configuration`, `--verbosity`, `--quiet`, `--no-color`.
- Named configurations under `~/.config/macctl` with `MACCTL_*` overrides.
- Groups: `system` (os, hardware, kernel, battery), `disk` (volume, container,
  image), `power` (settings, schedule, assertion), `network` (service, dns,
  reachability, wifi), `service` (agent, daemon), `security` (gatekeeper,
  signature, filevault, sip, identity), `config`, `info`.
- Homebrew formula with shell completions; CI and tag-driven release workflow.
