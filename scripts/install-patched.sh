#!/usr/bin/env bash
# Releases come from CI: `brew install leonsilicon/formulae/rift` installs the
# `leon` branch (an upstream release plus these patches), which
# .github/workflows/leon-sync.yml rebases onto each upstream release and releases.
#
# This script is for trying a local change before pushing it: it builds this
# checkout, signs it with the local "Rift Local Signing" identity (the same one CI
# uses), and installs it over the Homebrew Rift.app that the git.acsandmann.rift
# launch agent runs. The next `brew upgrade`/`brew reinstall` puts the CI build back.
#
# Signing: the Accessibility grant is tied to the signing certificate. The
# identity lives in ~/Library/Keychains/rift-local.keychain-db; its password is
# the login-keychain item "rift-local-keychain". Builds signed with it keep the
# grant. After running a build signed by someone else (such as acsandmann/tap/rift), run
# `tccutil reset Accessibility git.acsandmann.rift` and re-enable Rift in
# System Settings > Privacy & Security > Accessibility once.
set -euo pipefail

src="$(cd "$(dirname "$0")/.." && pwd)"
toolchain="${RIFT_TOOLCHAIN:-1.100.1}"
keychain="$HOME/Library/Keychains/rift-local.keychain-db"
identity="19717AD2D9764B862B4F6F0C150D32DD75029358"

(cd "$src" && cargo "+$toolchain" build --release --locked --package rift-wm --bin rift)

app="$(brew --prefix)/opt/rift/Rift.app"
stage="$(mktemp -d)/Rift.app"
cp -R "$app" "$stage"
cp "$src/target/release/rift" "$stage/Contents/MacOS/rift"
strip -x "$stage/Contents/MacOS/rift"
security unlock-keychain -p "$(security find-generic-password -s rift-local-keychain -a "$USER" -w)" "$keychain"
codesign --force --keychain "$keychain" --sign "$identity" --identifier git.acsandmann.rift "$stage"

# opt/ is a symlink into the Cellar; replace the real bundle.
target="$(cd "$app" && pwd -P)"
rm -rf "$target"
mv "$stage" "$target"
# Rift runs as its own launch agent (git.acsandmann.rift, from `rift service install`),
# not brew services: `brew services restart` would start a second, conflicting agent.
"$target/Contents/MacOS/rift" service restart
"$target/Contents/MacOS/rift" --version
