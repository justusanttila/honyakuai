#!/usr/bin/env bash
# Moves the shared packages' pins in pubspec.yaml to the commit each
# package's main branch is at now. With names, moves only those:
#
#   tool/bump_packages.sh                  # every package
#   tool/bump_packages.sh encrypted_sync   # just this one
#
# Commit the change on its own ("Take the latest shared packages"); CI on
# the pull request shows whether the app still builds and passes with them.
set -euo pipefail
cd "$(dirname "$0")/.."

ALL="multi_provider_ai conversation_ui drift_row_sync encrypted_sync anttila_updater account_databases read_aloud speech_input"
names="${*:-$ALL}"

for name in $names; do
  case " $ALL " in *" $name "*) ;; *) echo "Not a shared package: $name" >&2; exit 1 ;; esac
  head=$(git ls-remote "https://github.com/justusanttila/$name.git" refs/heads/main | cut -f1)
  if [ -z "$head" ]; then
    echo "Could not read main of $name" >&2
    exit 1
  fi
  # The ref: line inside this package's entry.
  old=$(awk -v name="$name" '
    $0 == "  " name ":" { inside = 1; next }
    inside && /^  [^ ]/ { exit }
    inside && $1 == "ref:" { print $2; exit }
  ' pubspec.yaml)
  if [ -z "$old" ]; then
    echo "pubspec.yaml gives no git ref for $name" >&2
    exit 1
  fi
  if [ "$old" = "$head" ]; then
    echo "$name: already at ${head:0:7}"
    continue
  fi
  awk -v name="$name" -v head="$head" '
    $0 == "  " name ":" { inside = 1 }
    inside && /^  [^ ]/ && $0 != "  " name ":" { inside = 0 }
    inside && $1 == "ref:" { sub(/ref: .*/, "ref: " head); inside = 0 }
    { print }
  ' pubspec.yaml > pubspec.yaml.new && mv pubspec.yaml.new pubspec.yaml
  echo "$name: ${old:0:7} -> ${head:0:7}"
done
