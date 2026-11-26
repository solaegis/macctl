# macctl

One consistent, scriptable command line for macOS, modelled on `gcloud`.

macOS ships dozens of management tools (`diskutil`, `pmset`, `networksetup`,
`scutil`, `launchctl`, `spctl`, `codesign`, `fdesetup`, ...), each with its own
flags and its own output format. `macctl` wraps them behind one grammar and one
output contract:

```text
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

## Next steps

- [Install](install.md) via Homebrew or from a checkout
- Browse the [command surface](commands.md)
- Learn [output formats and filters](output.md)
- Run the [zsh examples](examples.md) gallery
- Source and issues: [github.com/solaegis/macctl](https://github.com/solaegis/macctl)
