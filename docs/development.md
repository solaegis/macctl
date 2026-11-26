# Development

Requires Swift 6 (Xcode 16 or the matching Command Line Tools) and
[go-task](https://taskfile.dev).

```bash
task build          # debug build
task test           # unit tests (swift-testing, parsers run on captured fixtures)
task smoke          # run every command against this Mac
task formula:test   # style, audit, install, and test the formula in a throwaway tap
task install        # release build into ~/.local/bin with zsh completion
task docs:serve     # local MkDocs Material preview
task docs:build     # strict site build into site/
```

## Layout

- `Sources/MacCtlCore`: value model, renderers, filters, config store, process
  runner, and one provider per group under `Providers/`. Providers expose pure
  `parse...` functions so every parser is tested without running tools.
- `Sources/macctl`: the command tree (swift-argument-parser).
- `examples/`: runnable zsh automation samples.
- `packaging/homebrew/macctl.rb.tmpl`: formula template rendered per release.
- `docs/`: MkDocs Material content for this site.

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
