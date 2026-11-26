# macctl

One consistent, scriptable command line for macOS, modelled on `gcloud`.

**Docs:** [solaegis.github.io/macctl](https://solaegis.github.io/macctl/) ·
**Examples:** [examples/](examples/)

macOS ships dozens of management tools (`diskutil`, `pmset`, `networksetup`,
`scutil`, `launchctl`, `spctl`, `codesign`, `fdesetup`, ...), each with its own
flags and its own output format. `macctl` wraps them behind one grammar and one
output contract:

```
macctl GROUP RESOURCE VERB [ARGS] [FLAGS]
```

```console
$ macctl disk volume list --filter='kind=apfs-volume mounted=true' --format='table(identifier,name,mount_point)'
IDENTIFIER  NAME                 MOUNT_POINT
disk3s1     Macintosh HD - Data  /System/Volumes/Data
disk3s3s1   Macintosh HD         /
disk3s4     Preboot              /System/Volumes/Preboot

$ macctl network service describe Wi-Fi --format=json
$ macctl security signature describe /Applications/Safari.app
$ macctl power assertion list --filter='type~Sleep' --limit=5
```

## Install

```bash
brew install solaegis/tap/macctl
```

That builds from source with the Swift toolchain in the Xcode Command Line
Tools (Swift 6 or newer) and installs bash, zsh, and fish completions. To track
`main` instead of releases:

```bash
brew install --HEAD solaegis/tap/macctl
```

From a checkout, `task install` installs to `~/.local/bin` (override with
`PREFIX=/usr/local task install`).

## Commands

Most of the surface is read-only. `focus` can mutate via your Shortcuts
mappings and supports command-local `--dry-run` on activate/clear/restore.

| Group | Resource | Verbs | Backed by |
|---|---|---|---|
| `system` | `os` | describe | `sw_vers` |
| | `hardware` | describe | `system_profiler SPHardwareDataType` |
| | `kernel` | describe, list | `sysctl` |
| | `battery` | describe | `pmset -g batt` |
| `disk` | `volume` | list, describe | `diskutil list/info -plist` |
| | `container` | list | `diskutil apfs list -plist` |
| | `image` | list | `hdiutil info -plist` |
| `power` | `settings` | describe | `pmset -g` |
| | `schedule` | list | `pmset -g sched` |
| | `assertion` | list | `pmset -g assertions` |
| `network` | `service` | list, describe | `networksetup` |
| | `dns` | list | `scutil --dns` |
| | `reachability` | describe | `scutil -r` |
| | `wifi` | describe, list | `system_profiler SPAirPortDataType` |
| `service` | `agent` | list, describe | `launchctl list/print gui/UID` |
| | `daemon` | list (root), describe | `launchctl list/print system` |
| `security` | `gatekeeper` | describe, assess | `spctl` |
| | `signature` | describe | `codesign -dvv`, `codesign --verify` |
| | `filevault` | describe | `fdesetup status` |
| | `sip` | describe | `csrutil status` |
| | `identity` | list | `security find-identity -p codesigning` |
| `focus` | `mode` | list, describe, activate, clear | Do Not Disturb JSON DB; `shortcuts run` |
| | `status` | describe | Assertions.json |
| | `stack` | list, restore | `~/.local/share/macctl/focus_stack.json` |
| | `shortcut` | list, set, unset | `~/.config/macctl/focus_shortcuts` |
| `config` | properties, `configurations` | list, get, set, unset, create, activate, describe, delete | `~/.config/macctl` |
| `info` | | | installation and tool discovery |

### Focus setup

Listing and describing Focus modes reads
`~/Library/DoNotDisturb/DB/*.json`. Grant **Full Disk Access** to your
terminal (or the `macctl` binary) if those reads fail with permission denied.

There is no public API to switch Focus. Activation runs Shortcuts you own:

1. In Shortcuts, create one shortcut per mode that uses **Set Focus** (On until
   Turned Off), plus one that uses **Turn Off Focus**.
2. Run `shortcuts list --show-identifiers` and copy the UUIDs.
3. Map them:

```bash
macctl focus shortcut set com.apple.focus.personal-time <uuid>
macctl focus shortcut set clear <turn-off-uuid>
```

Then:

```bash
macctl focus status describe
macctl focus mode activate com.apple.focus.personal-time --dry-run
macctl focus mode activate com.apple.focus.personal-time
macctl focus stack restore
```

`activate` and `clear` push the previous state onto a restore stack;
`stack restore` pops it. `--dry-run` prints the intended `shortcuts run`
command and does not change Focus or the stack.

`macctl GROUP --help` lists resources and `macctl GROUP RESOURCE VERB --help`
documents each command.

## Output

Every command accepts these flags (after the command, as in
`macctl disk volume list --format=json`):

| Flag | Meaning |
|---|---|
| `--format=json\|yaml\|table\|value` | Output format. `list` defaults to `table`, `describe` to `yaml`. |
| `--format='table(a,b.c)'` | Projection: choose and order fields; dotted paths reach nested fields. |
| `--filter=EXPR` | Filter list results (see below). |
| `--limit=N` | Return at most N results, applied after `--filter`. |
| `--configuration=NAME` | Use a named configuration for this command only. |
| `--verbosity=debug` | Print each backing command and its exit status to stderr. |
| `-q`, `--quiet` | Suppress informational messages on stderr. |
| `--no-color` | Plain table headers (also off when stdout is not a TTY or `NO_COLOR` is set). |

Data goes to stdout and messages go to stderr, so `--format=json | jq` is
always safe.

### Filters

Terms are separated by spaces and must all match (`AND` is accepted and
ignored). Keys are field names or dotted paths.

| Term | Matches when |
|---|---|
| `key:value` | field contains `value` (case-insensitive); `key:*` means the field is non-empty |
| `key=value` / `key!=value` | field equals / does not equal `value` (case-insensitive) |
| `key~regex` | field matches the regular expression |
| `key<n`, `key<=n`, `key>n`, `key>=n` | numeric comparison |
| `NOT term`, `-term` | negation |

Arrays match when any element matches: `nameservers:10.1.1.21`. `OR` is not
supported yet.

## Configuration

Named configurations live in `~/.config/macctl` (override with
`MACCTL_CONFIG_DIR` or `XDG_CONFIG_HOME`), like `gcloud config`:

```bash
macctl config set format json                  # core/format
macctl config set network/default_service Wi-Fi
macctl config configurations create work       # creates and activates
macctl config configurations activate default
macctl config list --all
```

| Property | Effect |
|---|---|
| `core/format` | Default output format for every command |
| `core/verbosity` | Default stderr log level |
| `core/disable_color` | `true` disables table colour |
| `network/default_service` | Service used by `network service describe` with no argument |
| `privilege/mode` | Reserved; `sudo` is the only mode in this release |

Precedence is flag, then environment (`MACCTL_CORE_FORMAT`,
`MACCTL_ACTIVE_CONFIG`, ...), then the configuration file, then the default.

## Privileges

macctl never elevates by itself. Commands that need root (today only
`service daemon list`) fail with exit code 4 and a hint to re-run under `sudo`.
When run with `sudo`, `service agent describe` still targets the invoking
user's GUI session (via `SUDO_UID`). A persistent privileged helper is planned
for a later phase; see [docs/PLAN.md](docs/PLAN.md).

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

Errors print as `ERROR: (macctl.disk.volume.describe) [not-found] volume 'x' was not found`.

## Development

Requires Swift 6 (Xcode 16 or the matching Command Line Tools) and
[go-task](https://taskfile.dev).

```bash
task build          # debug build
task test           # unit tests (swift-testing, parsers run on captured fixtures)
task smoke          # run every command against this Mac
task formula:test   # style, audit, install, and test the formula in a throwaway tap
task install        # release build into ~/.local/bin with zsh completion
task docs:serve     # local MkDocs preview (https://solaegis.github.io/macctl/)
task docs:build     # strict docs build into site/
```

Layout:

- `Sources/MacCtlCore`: value model, renderers, filters, config store, process
  runner, and one provider per group under `Providers/`. Providers expose pure
  `parse...` functions so every parser is tested without running tools.
- `Sources/macctl`: the command tree (swift-argument-parser).
- `packaging/homebrew/macctl.rb.tmpl`: formula template rendered per release.

## Releasing

1. Bump `MacCtlVersion.current` in `Sources/MacCtlCore/Version.swift` and
   update `CHANGELOG.md`.
2. Tag and push: `git tag v0.2.0 && git push origin v0.2.0`.
3. The Release workflow checks the tag against the source version, runs the
   tests, publishes a GitHub release with a universal binary, renders the
   formula from the tag tarball, and commits it to `solaegis/homebrew-tap`
   (needs the `HOMEBREW_TAP_TOKEN` secret).

## License

MIT
