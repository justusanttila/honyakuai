#!/bin/bash
# Sets up Flutter and the sibling packages for Claude Code on the web, so
# `flutter analyze` and `flutter test` work in a cloud session.
set -euo pipefail

if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

# The release CI and the builds use (.github/actions/setup).
FLUTTER_VERSION=3.50.3
FLUTTER_DIR=/opt/flutter
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$(pwd)}"
PARENT_DIR="$(dirname "$PROJECT_DIR")"
PACKAGES="multi_provider_ai conversation_ui drift_row_sync encrypted_sync anttila_updater account_databases read_aloud speech_input"

if [ ! -x "$FLUTTER_DIR/bin/flutter" ]; then
  git clone --depth 1 -b "$FLUTTER_VERSION" \
    https://github.com/flutter/flutter.git "$FLUTTER_DIR"
fi
ln -sf "$FLUTTER_DIR/bin/flutter" /usr/local/bin/flutter
ln -sf "$FLUTTER_DIR/bin/dart" /usr/local/bin/dart
if [ -n "${CLAUDE_ENV_FILE:-}" ]; then
  echo "export PATH=\"$FLUTTER_DIR/bin:\$PATH\"" >> "$CLAUDE_ENV_FILE"
fi
flutter --disable-analytics >/dev/null 2>&1 || true
flutter --version

# pubspec.yaml takes the packages from git; local work points them at
# ../packages/<name> with pubspec_overrides.yaml. Use a clone next to this
# repo when the session has one, otherwise clone it there.
mkdir -p "$PARENT_DIR/packages"
overrides="dependency_overrides:"
for name in $PACKAGES; do
  link="$PARENT_DIR/packages/$name"
  if [ ! -e "$link" ]; then
    if [ ! -d "$PARENT_DIR/$name/.git" ]; then
      git clone --depth 1 "https://github.com/justusanttila/$name" "$PARENT_DIR/$name" ||
        echo "Could not clone $name; add the repo to the session to run tests." >&2
    fi
    [ -d "$PARENT_DIR/$name" ] && ln -sfn "$PARENT_DIR/$name" "$link"
  fi
  [ -e "$link" ] && overrides="$overrides
  $name:
    path: ../packages/$name"
done
[ -f "$PROJECT_DIR/pubspec_overrides.yaml" ] ||
  printf '%s\n' "$overrides" > "$PROJECT_DIR/pubspec_overrides.yaml"

cd "$PROJECT_DIR"
flutter pub get
