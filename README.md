# HonyakuAI

HonyakuAI is a Flutter app (Linux, Windows and Android) for translating Japanese EPUB novels into English using LLM providers, with persistent translation progress, glossary tooling, and EPUB export.

## Current App State

The current app supports:

- Multi-provider AI translation (OpenAI, Anthropic, Venice, OpenRouter, Grok, KoboldCPP, FakeAI)
- Streaming translation with pause/resume/cancel
- Batch-based chapter translation with persisted progress in SQLite (Drift)
- Optional metadata translation (book title, author, chapter titles)
- Projects: one per series, each with its own glossary and any number of books, all open for review and editing
- Built-in glossary editor plus optional YAML glossary import (per project)
- AI-suggested glossary entry capture during translation
- Partial or full translated EPUB export
- Syosetu import: paste a link to any page of a Narou novel (or pick a saved page) and every episode is downloaded into one translation job
- Chapter/batch reset controls for reruns
- On Android: translation runs and Syosetu imports keep going with the screen off or the app in the background, behind a notification, and a second notification says when they finished

For an implementation-level walkthrough, see [`technical_architecture.md`](technical_architecture.md).

## Translation Workflow

1. Configure AI provider, API key (if required), and model.
2. Pick or create a project, add an EPUB file to it and optionally import a glossary YAML file.
3. Choose metadata and/or content batches to translate.
4. Start translation and monitor progress.
5. Export translated output to EPUB.

## Development

### Prerequisites

- Flutter SDK (stable channel)
- Platform toolchain for your target: the desktop OS's own, or the Android SDK

### Run

```bash
flutter pub get
flutter run -d linux
# or: flutter run -d windows
```

### Android

```bash
flutter build apk --release --target-platform android-arm64
```

The release build is signed with `android/key.properties` (or the
`ANDROID_*` environment variables) when there is one, and with the
machine's debug key otherwise, in which case an APK built on another
machine doesn't install over it.
Picked books and glossaries are copied into the app's own storage, since
Android gives no lasting path to the original, and exports go through the
system's save dialog. Background work lives in
`lib/services/background_work.dart` and can be turned off in Settings.

### Builds on GitHub

`Build` in the Actions tab (Run workflow) builds an Android APK, a Windows
installer and a Linux bundle, with a box for each. Every file is named
after the version in `pubspec.yaml` and the run number, which is also the
build number. `CI` runs analyze and the tests on pull requests.

Both read these repository secrets:

- `PACKAGES_TOKEN`: a token that can read `multi_provider_ai` and
  `conversation_ui`, which are checked out beside the app.
- `ANDROID_KEYSTORE` (the .jks file, base64), `ANDROID_KEYSTORE_PASSWORD`,
  `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`: the APK's signing key.
  Without them the APK is signed with a throwaway debug key.

### Quality checks

```bash
flutter analyze
flutter test
```

## Notes

- `fakeai-*` models are useful for local UI/flow testing without API cost.
- API keys are not required for `KoboldCPP` and `fakeai` providers.
