# Focus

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

The [focus-dry-run.zsh](https://github.com/solaegis/macctl/blob/main/examples/focus-dry-run.zsh)
example stays on `--dry-run` unless you pass `--live`.
