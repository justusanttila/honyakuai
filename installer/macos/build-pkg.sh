#!/usr/bin/env bash
# The macOS installer (.pkg), made by the build workflow from a release
# build:
#
#   flutter build macos --release --build-name=1.0.0 --build-number=42
#   installer/macos/build-pkg.sh 1.0.0 42 HonyakuAI-1.0.0-42-macos.pkg
#
# It always installs to /Applications/HonyakuAI.app and replaces the copy
# there. Dragging the app across from a disk image goes through Finder,
# which can't replace an app that is still open and offers to keep both, so
# an update would leave "HonyakuAI 2" beside the old one. The installer
# quits HonyakuAI first (scripts/preinstall) and is not relocatable, so it
# never updates a stray copy in Downloads instead. The user's books and
# settings live under the app's id, outside the app, and stay as they are.
set -euo pipefail

version=$1
build=$2
out=$3
here=$(cd "$(dirname "$0")" && pwd)
app=build/macos/Build/Products/Release/HonyakuAI.app

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/root/Applications"
ditto "$app" "$work/root/Applications/HonyakuAI.app"

pkgbuild --analyze --root "$work/root" "$work/components.plist"
plutil -replace 0.BundleIsRelocatable -bool NO "$work/components.plist"

pkgbuild --root "$work/root" --component-plist "$work/components.plist" \
  --scripts "$here/scripts" --identifier dev.anttila.honyakuai.pkg \
  --version "$version.$build" --install-location / "$work/honyakuai.pkg"
productbuild --package "$work/honyakuai.pkg" "$out"
