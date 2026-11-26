# Releasing macctl

How to cut and publish a new macctl release. Pushing a version tag starts
[`.github/workflows/release.yml`](.github/workflows/release.yml), which builds
a universal binary, publishes a GitHub Release, and updates the Homebrew
formula in `solaegis/homebrew-tap`.

## Versioning

- Tags are semantic: `vMAJOR.MINOR.PATCH` (for example `v0.2.0`).
- The tag without the leading `v` must match `MacCtlVersion.current` in
  [`Sources/MacCtlCore/Version.swift`](Sources/MacCtlCore/Version.swift). The
  Release workflow fails if they disagree.
- [`CHANGELOG.md`](CHANGELOG.md) should have a heading for that version, for
  example `## 0.2.0 (YYYY-MM-DD)`, with a fresh empty `## Unreleased` above it.
- Never force-push `main` or an existing release tag.

## Secrets (GitHub Actions)

| Secret | Purpose |
|---|---|
| `HOMEBREW_TAP_TOKEN` | Fine-grained PAT with **Contents: read and write** on `solaegis/homebrew-tap` only. Used to commit `Formula/macctl.rb`. |

If the secret is missing, the Release job still publishes the GitHub Release and
attaches `dist/macctl.rb` as a run artifact; tap update is skipped with a
warning.

No code signing, notarization, or Sparkle secrets: the release asset is an
unsigned universal CLI tarball. Homebrew users build from source via the tap.

## Checklist

Replace `X.Y.Z` with the version you are shipping (for example `0.2.0`).

### 1. Local verify

On a Mac with Swift 6 (Xcode Command Line Tools or Xcode):

```bash
task test
task smoke
task formula:test
task docs:build
```

All must pass. `task smoke` may skip not-found (exit 3) and permission-denied
(exit 4) commands; it must not report FAIL. Run tests unsandboxed if needed
(SwiftPM nests `sandbox-exec`).

### 2. Version and notes

- Set `MacCtlVersion.current = "X.Y.Z"` in
  [`Sources/MacCtlCore/Version.swift`](Sources/MacCtlCore/Version.swift).
- Move Unreleased notes under `## X.Y.Z (YYYY-MM-DD)` in
  [`CHANGELOG.md`](CHANGELOG.md); leave an empty `## Unreleased` at the top.
- Confirm user docs match the ship: [`README.md`](README.md), public pages under
  [`docs/`](docs/) (MkDocs; `PLAN.md` stays unpublished), and
  [`examples/`](examples/) if the surface changed.
- Commit on a feature branch, merge to local `main`, and keep `main` clean
  before tagging.

### 3. Push `main`

```bash
git push origin main
```

Only with express permission to update remote `main`.

### 4. CI green

Confirm the CI workflow on that `main` commit is green
(`gh run list --branch main --limit 5`). Do not tag a red commit.

### 5. Tag and push the tag

```bash
git checkout main
git pull --ff-only
git tag -a "vX.Y.Z" -m "macctl X.Y.Z"
git push origin "vX.Y.Z"
```

Pushing the tag starts the **Release** workflow. The tag must already match
`MacCtlVersion.current` on that commit.

### 6. Watch the Release workflow

It should:

1. Check `vX.Y.Z` against `MacCtlVersion.current`.
2. Run `swift test`.
3. Build a universal (`arm64` + `x86_64`) release binary.
4. Attach `macctl-X.Y.Z-macos-universal.tar.gz` and its `.sha256` to a GitHub
   Release titled `macctl X.Y.Z` (notes from `gh release create --generate-notes`).
5. Render `Formula/macctl.rb` from
   [`packaging/homebrew/macctl.rb.tmpl`](packaging/homebrew/macctl.rb.tmpl)
   (hashes the GitHub source tarball for the tag).
6. Commit `macctl X.Y.Z` to `solaegis/homebrew-tap` when `HOMEBREW_TAP_TOKEN`
   is set.

Watch with `gh run list --workflow=release.yml --limit 3` and open the run if
anything fails.

If the tap update fails but the GitHub Release exists, finish by hand:

```bash
scripts/render-formula.sh X.Y.Z > /tmp/macctl.rb
# copy into solaegis/homebrew-tap Formula/macctl.rb and push
```

### 7. Smoke after publish

- Release assets: `macctl-X.Y.Z-macos-universal.tar.gz` (+ `.sha256`) on the
  GitHub Release.
- Tap: `brew install solaegis/tap/macctl` (or upgrade) builds and installs;
  `macctl --version` prints `X.Y.Z`.
- Docs site (after a Pages deploy from `main`): 
  [solaegis.github.io/macctl](https://solaegis.github.io/macctl/) still loads.
  Pages deploys from [`.github/workflows/pages.yml`](.github/workflows/pages.yml)
  on docs changes, not from the Release tag itself; ensure docs commits are on
  `main` before or with the release.

### 8. Optional follow-ups

- Announce on whatever channel you use for solaegis CLIs.
- For a docs-only update with no version bump, push `main` and let Pages rebuild;
  do not retag.

## Flow

```text
bump Version.swift + CHANGELOG → push main → CI green → tag vX.Y.Z → Release → tap
```

## Related

- [`CHANGELOG.md`](CHANGELOG.md) — human release notes
- [`README.md`](README.md) — install and command overview
- [`docs/PLAN.md`](docs/PLAN.md) — roadmap (not published on the docs site)
- [`AGENTS.md`](AGENTS.md) — before release: `task test`, `task smoke`,
  `task formula:test`
