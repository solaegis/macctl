# Output and filters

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

## Filters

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

## Examples

```bash
macctl disk volume list \
  --filter='kind=apfs-volume mounted=true' \
  --format='table(identifier,name,mount_point)'

macctl power assertion list --filter='type~Sleep' --limit=5

macctl system os describe --format=json | jq -r .product_version
```
