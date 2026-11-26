# Changelog

## Unreleased

## 0.2.0 (2026-11-26)

- `focus` group: list/describe modes and status from the Do Not Disturb JSON
  DB; activate/clear via mapped Shortcuts UUIDs; restore stack with
  `focus stack restore`; `focus shortcut` map management; command-local
  `--dry-run` on mutators. Early mutators ahead of Phase 2 global flags.
- Runnable zsh examples under `examples/` with shared exit-code helpers.
- MkDocs Material docs site and GitHub Pages workflow
  (`https://solaegis.github.io/macctl/`).
- `RELEASE.md` release checklist for tag, tap, and Homebrew verify.

## 0.1.0 (2026-11-26)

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
