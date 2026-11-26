#!/usr/bin/env bash
# Lint, audit, install, and test the Homebrew formula from the current
# commit without publishing anything. A throwaway tap is created and removed,
# and the formula installs from a local tarball of HEAD.
#
#   scripts/brew-local-test.sh
#
# Commit first: uncommitted changes are not in the tarball.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
tap="${MACCTL_TEST_TAP:-solaegis/macctl-local}"
version="$(sed -n 's/.*current = "\(.*\)".*/\1/p' "$root/Sources/MacCtlCore/Version.swift")"
work="$(mktemp -d)"
tarball="$work/macos-cli-${version}.tar.gz"

cleanup() {
  brew uninstall --formula "$tap/macctl" >/dev/null 2>&1 || true
  brew untap "$tap" >/dev/null 2>&1 || true
  rm -rf "$work"
}
trap cleanup EXIT

if brew list --formula macctl >/dev/null 2>&1; then
  echo "brew-local-test: macctl is already installed from another tap; uninstall it first" >&2
  exit 1
fi

git -C "$root" archive --format=tar.gz --prefix="macos-cli-${version}/" -o "$tarball" HEAD
sha="$(shasum -a 256 "$tarball" | awk '{print $1}')"

brew tap-new --no-git "$tap" >/dev/null
# Homebrew 5+ refuses formulae from taps that have not been trusted.
if brew commands --quiet | grep -qx trust; then
  brew trust "$tap" >/dev/null
fi
formula="$(brew --repository "$tap")/Formula/macctl.rb"

echo "==> style and audit (published URL)"
"$root/scripts/render-formula.sh" "$version" "$sha" > "$formula"
brew style "$tap/macctl"
brew audit --formula --strict "$tap/macctl"

echo "==> install from local tarball"
sed -i '' "s#^  url \".*\"#  url \"file://${tarball}\"#" "$formula"
HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_FROM_API=1 brew install --build-from-source "$tap/macctl"

echo "==> brew test"
brew test "$tap/macctl"
"$(brew --prefix)/bin/macctl" system os describe
test -f "$(brew --prefix)/share/zsh/site-functions/_macctl"
echo "==> formula OK"
