# Working on macctl

- Grammar is always `GROUP RESOURCE VERB`. New leaf commands conform to
  `MacCtlCommand`, take `@OptionGroup var globals: GlobalOptions`, and call
  `ctx.list` or `ctx.describe`. Never print data any other way.
- Backing-tool logic lives in `Sources/MacCtlCore/Providers`. Each provider has a
  thin `func x(_ runner:)` that runs the tool and a pure `parseX` that is unit
  tested against captured output (scrub serials, UUIDs, SSIDs, and addresses).
- Prefer `-plist` / `-json` output from the tool over text parsing.
- Map failures to `MacCtlError` categories (not-found, permission-denied, ...);
  do not let a backing tool's raw exit status leak through.
- Field names are snake_case and stable once released; add fields, do not rename.
- Mutating verbs (Phase 2+) must support `--dry-run` and require explicit
  resource identifiers. macctl never calls `sudo` itself.
- `swift build` and `swift test` fail inside the Claude Code sandbox (SwiftPM
  nests sandbox-exec); run them unsandboxed.
- No em dash characters anywhere (code, docs, commits). No AI attribution
  trailers in commits.
- Before release: `task test`, `task smoke`, `task formula:test`.
