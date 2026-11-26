# macctl plan

A `gcloud`-style CLI that unifies the macOS command-line tools behind one
grammar, one output contract, and one configuration system.

## Decisions

| Question | Decision |
|---|---|
| Language | Swift 6 with swift-argument-parser. Native framework access (IOKit, LocalAuthentication, SMAppService) for later phases; one binary. |
| Audience | Both humans and automation: tables by default, stable JSON/YAML/value output and exit codes for scripts. |
| Privilege model | `sudo` only for now. macctl never elevates itself; privileged verbs fail with exit 4 and a hint. A persistent helper is a later phase. |
| Scope | Phase 1 is read-only across system, disk, power, network, service, and security. Mutating verbs arrive in Phase 2 behind `--dry-run`, `--yes`, and an audit log. |
| Third-party tools | Built-in tools only for now. `bluetooth` (needs `blueutil`) is deferred and will be optional. |
| Distribution | Homebrew formula in `solaegis/homebrew-tap`, built from source, with completions. A signed and notarized `.pkg` waits for the privileged helper. |
| Name | `macctl`. |

## Grammar

```
macctl GROUP RESOURCE VERB [ARGS] [FLAGS]
```

Verbs are `list`, `describe`, `create`, `update`, `delete`, plus domain verbs
(`assess`, `start`, `stop`, `repair`, `restore`, `kickstart`). Commands never
act on "everything": mutating verbs require explicit resource identifiers.

## Output contract

Every backing tool's output is normalized into ordered records (`Value` /
`Record`) before rendering. Prefer machine formats from the tool (`-plist`,
`-json`, `system_profiler -json`); fall back to text parsers isolated per
provider and tested against captured fixtures.

Global flags: `--format` (with projections), `--filter`, `--limit`,
`--configuration`, `--verbosity`, `--quiet`, `--no-color`. Phase 2 adds
`--dry-run` and `--yes`.

## Phases

### Phase 1: foundation and read-only surface (done in 0.1.0)

- Command tree, global flags, gcloud-style error messages and exit codes.
- Renderers (json, yaml, table, value) with projections; client-side filters.
- Named configurations in `~/.config/macctl` with environment overrides.
- Read-only resources: see the command table in the README.
- Homebrew formula, CI, and tag-driven release workflow.

### Phase 2: mutating operations with safety

- `--dry-run` (print the exact backing commands), `--yes`, and confirmation
  prompts for destructive verbs; `--quiet` disables prompts and requires `--yes`.
- Audit log of every mutation at `~/.local/share/macctl/audit.log`.
- `disk volume mount/unmount/eject/repair`, `disk image attach/detach`.
- `network service update` (DHCP, manual IPv4, IPv6 mode, DNS, search domains).
- `power settings update`, `power schedule create/delete`.
- `preferences` group (`defaults` read/write/delete by domain and key).
- `print queue list/create/delete/set-default` (`lpadmin`, `lpstat`).

### Phase 3: security, backup, services

- `backup` group (`tmutil`): status, destination list, start, snapshot list/thin,
  exclusion list/add/remove, restore.
- `service agent/daemon bootstrap/bootout/kickstart/enable/disable`.
- `file attribute list/set/delete` (`xattr`), `file metadata describe` (`mdls`),
  `file search` (`mdfind`), `file index describe/update` (`mdutil`).
- `identity user list/describe`, `identity group list` (`dscl`, `dseditgroup`);
  mutating user and Secure Token verbs stay opt-in because MDM usually owns them.

### Phase 4: fleet and profile features

- `OR` and parentheses in `--filter`; `--sort-by`; `--page-size`.
- `macctl help TOPIC` pages (formats, filters, configurations).
- Optional `bluetooth` group when `blueutil` is installed.
- Wi-Fi adapter with `wdutil` (root) and `system_profiler` backends.

### Phase 5: privileged helper and distribution

- `macctl auth elevate`: install an SMAppService launch daemon once, then run
  privileged verbs through it over XPC, optionally gated by Touch ID.
- Signed and notarized `.pkg` (the helper needs a bundle); keep Homebrew for
  the CLI.
- Man page generation and an integration matrix across the last three macOS
  releases.

## Risks

| Risk | Mitigation |
|---|---|
| Text output changes between macOS releases | Prefer plist/JSON; keep text parsers behind provider functions with fixture tests; smoke test in CI on each runner image. |
| Tools refuse to run inside sandboxes (`networksetup` AuthorizationCreate, `sysctl`) | Map to `permission-denied` with a clear message rather than empty output. |
| `sudo` friction for automation | Phase 5 helper; until then, privileged verbs fail fast with exit 4. |
| Deprecated tools (`airport` replaced by `wdutil`) | Adapter per resource with runtime backend selection. |
| Destructive mistakes | Explicit identifiers, `--dry-run`, confirmation, audit log. |
