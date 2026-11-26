# Install

## Homebrew

```bash
brew install solaegis/tap/macctl
```

That builds from source with the Swift toolchain in the Xcode Command Line
Tools (Swift 6 or newer) and installs bash, zsh, and fish completions. To track
`main` instead of releases:

```bash
brew install --HEAD solaegis/tap/macctl
```

## From a checkout

Requires [go-task](https://taskfile.dev) and Swift 6. From the repository root:

```bash
task install
```

This installs to `~/.local/bin` (override with `PREFIX=/usr/local task install`)
and writes a zsh completion script under `PREFIX/share/zsh/site-functions`.

## Verify

```bash
macctl --version
macctl info --format=yaml
```
