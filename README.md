# HonyakuAI

HonyakuAI is a Flutter app (Linux, Windows, macOS, Android, iPhone and iPad) for reading untranslated novels: it translates web novels and book files from any language (with special rules for Japanese, Chinese and Korean) into the language you choose, using LLM providers, with persistent translation progress, glossary tooling, and EPUB export.

## Current App State

The current app supports:

- AI translation with the providers of the `multi_provider_ai` package (OpenAI, Anthropic, Google Gemini, OpenRouter, Venice, Grok and more) and any number of OpenAI-compatible servers of your own, such as KoboldCpp, with tool calls where the model has them
- Long-context translation: a book's batches share one growing conversation, served from the provider's prompt cache, with a context length setting and pruning of old batches
- Any source language: the book's language is detected at import (asked only when unsure, and changeable in the book's settings); honorifics can be kept or dropped per series; Settings has a single Translation language
- Checks on every batch (missing pages, cut-off answers, untranslated text left over, lost paragraphs, length, glossary use, translations one paragraph off) with automatic retries, and clear reasons when a batch fails
- A library of series and books, and a page per book with its synopsis and tags (translated on request), bars for chapters read / translated / loaded, Continue reading, and a Translate button into the book's Translate / Review screen
- Read as is: add a book just to read it in its own language (or the original, for learners, with Ask explaining selected words); books already in your translation language are read as is automatically, and translating later is one tap
- Shelves (Reading, To read, or your own) to organize the library; a series or book can be on several
- Series: each with its own glossary and any number of books. Every imported web novel or book file gets a series of its own, named after it, unless you add it to an existing one; a series holding several stories can be split into one per book
- A paged chapter list (50 at a time) that opens where translating left off, with "From–to…", Load more chapters and Queue untranslated
- Browsing other books and series during a run, and a queue that translates books one after another
- Review tab: notes per chapter, arrows to step through the paragraphs with notes, hand edits with undo, and "Fix flagged", where the assistant suggests a fix for each flagged passage
- Chapter summaries, written while chapters are translated or made on request, so the assistant can look up what happened earlier
- Assistant tab: an editing assistant (Discuss/Edit) whose changes you approve, with find and replace across the book, recent chats and a task list for longer jobs
- A full screen paged reader with themes, page slider, find in the book, bookmarks, reader flags, an Ask panel that explains and fixes the selected words, and (on Android) volume button page turns
- Translate, Review and Assistant beside each other on wide windows
- Web novel import (Narou, Nocturne/Moonlight/Midnight, Kakuyomu), first N chapters now (or from a later chapter, skipping ones read elsewhere) and more later, and Follow, which checks for new chapters, tells you and loads them
- A library chat that finds novels on Syosetu, Kakuyomu and AlphaPolis, answers questions about your books, and sorts shelves, translates titles or queues books once you approve; novels that already have an English version say so
- Glossary editor with YAML import/export per series, and AI-suggested glossary entries
- Export as EPUB (also with the original), text or Markdown, the whole book or some chapters, and translation files that carry a book to another device or merge into one already there
- Backup and restore of all app data
- Sync between your devices with an anttila.dev account (Settings → App & Data): series, shelves, books, translations, glossaries, bookmarks, the reading place and pictures, end-to-end encrypted
- On Android: translation runs and imports keep going with the screen off or the app in the background, behind a notification, and a second notification says when they finished

For an implementation-level walkthrough, see [`technical_architecture.md`](technical_architecture.md).

## Translation Workflow

1. Configure AI provider, API key (if required), and model.
2. Import a web novel or a book file (EPUB, PDF, text or Markdown) from the library, open its book page, and optionally import a glossary YAML file for its series.
3. Choose the chapters to translate (or queue several books).
4. Start translation and monitor progress.
5. Review and fix the translation, read it from the book page, and export it to EPUB.

## Development

### Prerequisites

- Flutter SDK (stable channel)
- Platform toolchain for your target: the desktop OS's own, or the Android SDK

### Run

```bash
flutter pub get
flutter run -d linux --dart-define-from-file=cloud.json
# or: flutter run -d windows --dart-define-from-file=cloud.json
```

`cloud.json` names the anttila.dev cloud (its publishable key only);
without it the build has no sync.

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

`Build` in the Actions tab (Run workflow) builds for Android (APK), Windows,
Linux, macOS and iOS, and for Google Play, the App Store and the Microsoft
Store, with a box for each and boxes to send the store builds in. Its
channel makes a public or a beta build. The build number is
the part after the "+" of `version:` in `pubspec.yaml`: each run raises it
by one on `main`, pushes that, and names every file after the version and
that number. `CI` runs analyze and a smoke set of
tests on pull requests, and the full suite when started by hand.

To build on a computer, `git pull`, raise the number by one, build, and
commit and push the change; `flutter build` reads the number by itself.
Without a number of its own, a computer build won't install over a GitHub
build that has the same one.

Both read `PACKAGES_TOKEN`, a token that can read the shared packages
(`multi_provider_ai`, `conversation_ui`, `drift_row_sync`, `encrypted_sync`,
`anttila_updater`, `account_databases` and `local_speech`), which are checked out at the
commits `pubspec.yaml` pins. `Build` also reads:

- `ANDROID_KEYSTORE` (the .jks file, base64), `ANDROID_KEYSTORE_PASSWORD`,
  `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`: the APK's signing key.
  Without them the APK is signed with a throwaway debug key.
- The secrets of the store builds, listed at the top of
  `.github/workflows/build.yml`.

### Quality checks

```bash
flutter analyze
flutter test
```

## Notes

- Fake AI (search for it in the provider list) answers on the device, for
  trying the app out without API cost.
- Fake AI needs no API key, and a custom provider only if its server asks for one.

## License

Honyaku AI is licensed under the Functional Source License 1.1 with the Apache 2.0 future license (FSL-1.1-ALv2): see [LICENSE.md](LICENSE.md). Each version becomes Apache 2.0 two years after its release.
