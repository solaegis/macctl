# Commands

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

`macctl GROUP --help` lists resources and `macctl GROUP RESOURCE VERB --help`
documents each command. The live CLI help is the source of truth when a new
verb lands ahead of this page.

See [Focus](focus.md) for Shortcuts setup before using activate/clear/restore.
