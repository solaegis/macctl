#!/usr/bin/env bash
# Render the Homebrew formula for a tagged release.
#
#   scripts/render-formula.sh VERSION [SHA256] > macctl.rb
#
# Without SHA256 the script downloads the GitHub source tarball for
# vVERSION and hashes it, so the tag must already be pushed.
set -euo pipefail

version="${1:?usage: render-formula.sh VERSION [SHA256]}"
version="${version#v}"
sha="${2:-}"
repo="${MACCTL_REPO:-solaegis/macos-cli}"
root="$(cd "$(dirname "$0")/.." && pwd)"

if [[ -z "$sha" ]]; then
  url="https://github.com/${repo}/archive/refs/tags/v${version}.tar.gz"
  sha="$(curl -fsSL "$url" | shasum -a 256 | awk '{print $1}')"
fi

if [[ ! "$sha" =~ ^[0-9a-f]{64}$ ]]; then
  echo "render-formula: invalid sha256 '$sha'" >&2
  exit 1
fi

sed -e "s/@VERSION@/${version}/g" -e "s/@SHA256@/${sha}/g" \
  -e "s#solaegis/macos-cli#${repo}#g" \
  "$root/packaging/homebrew/macctl.rb.tmpl"
