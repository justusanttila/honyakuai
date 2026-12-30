# Honyaku AI

A Flutter app (Android, iOS, Windows, macOS, Linux) that translates whole books with AI
in batches sharing one conversation, checks every batch, and lets you
review, read and export the result.
[technical_architecture.md](technical_architecture.md) says where each part
lives and how a run works; read its section on an area before changing it.
[CONTRIBUTING.md](CONTRIBUTING.md) is the human version of this file.

## Checks

- `flutter analyze` must report nothing new. (One old info in
  `translation_screen.dart`, `unnecessary_this`, is known.)
- `dart format` only the files you changed. Another Flutter release's
  formatter lays out ~140 untouched files differently; don't commit that
  churn.
- **Tests while iterating:** only the files your change affects (grep
  `test/` for the class or behaviour). **The full suite**
  (`flutter test -j $(nproc)`) is the check at the end of a piece of work.
- Drift widget tests close their database inside `runAsync` after pumping
  an empty widget, or the test hangs.
- After changing Drift tables or generated models:
  `dart run build_runner build`. A table change raises `schemaVersion` in
  `AppDatabase` with a new step in `app_database_migrations.dart`; never
  change an older step.
- CI runs analyze and a smoke set of tests on pull requests (the full
  suite only when started by hand), so the local full suite is the real
  gate before a pull request. The Build workflow runs only when started by
  hand. Never add push triggers.

## Things that are easy to break

- **A run is bound to its book**, not to what is on screen: the user can
  browse other books while one translates, and changing the model mid-run
  doesn't rebuild the run.
- **EULA:** changing its text raises `honyakuEulaVersion`, which asks every
  user to accept again. Unreleased changes ride on the version already
  raised.
- **Stored formats:** backups, glossary YAML and synced rows are read by
  older and newer builds. A new format gets a new version and the old one
  stays readable.
- **Release notes and guide:** a user-visible change gets a line in the
  newest unreleased section of `CHANGELOG.md`, and `docs/guide/` (the guide
  shown on anttila.dev) changes with the feature.
- UI says "series" where code says project.

## Style

- State is Riverpod; providers that wire the runtime are in
  `lib/core/providers`, feature providers beside their feature. Domain
  classes take their dependencies in constructors and are tested without
  Flutter where possible.
- Widgets: hooks for local state; a `ConsumerStatefulWidget` is fine where
  lifecycle matters. Don't convert working widgets just to change style.
- Match the surrounding code. Doc comments are plain prose about what the
  user sees and why, not a restatement of the code.
- Commit subjects describe the visible change; the body says the cause. A
  behaviour fix comes with a test that fails without it.

## Cloud sessions

The packages (`multi_provider_ai`, `conversation_ui`, `drift_row_sync`,
`encrypted_sync`, `anttila_updater`, `account_databases`, `read_aloud`,
`speech_input`)
are git dependencies pinned to a commit in `pubspec.yaml`; CI and the builds check
out those commits. Moving a pin is a deliberate change of its own:
`tool/bump_packages.sh [name...]` moves pins to each package's `main`. The
session-start hook (`.claude/hooks/session-start.sh`) installs the Flutter
release CI uses, links checkouts at `../packages/<name>` and writes a
`pubspec_overrides.yaml` (never committed) pointing at them; it can clone
them only when their repositories are added to the session. The Android
SDK can't be downloaded there, so native changes must be tried on a device;
say so when handing them over.
