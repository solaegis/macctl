# Configuration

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
