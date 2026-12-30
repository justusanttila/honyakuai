# HonyakuAI

HonyakuAI is a reader for novels nobody has translated yet. It translates
web novels and books into your language with the AI provider you choose,
keeps names the same from start to finish, and lets you read the result in
the app or export it as an EPUB.

It runs on Android, iPhone and iPad, Windows, macOS and Linux. The first
public release is coming soon: see
[anttila.dev/honyakuai](https://anttila.dev/honyakuai).

## What it does

- **Web novels and book files:** import from Syosetu (Nocturne, Moonlight
  and Midnight included) and Kakuyomu, or open an EPUB, PDF, text or
  Markdown file. Follow a web novel to hear of new chapters.
- **Any source language:** the book's language is recognised when you import
  it, with special rules for Japanese, Chinese and Korean.
- **Your own AI provider:** OpenAI, Anthropic, Google Gemini, OpenRouter,
  Venice, Grok and more with your API key, or a model on your own computer
  through any OpenAI-compatible server.
- **Consistent translations:** a glossary for each series, and checks on
  every part for missing, cut-off or untranslated text, with automatic
  retries.
- **A reader:** full screen pages with themes, bookmarks and search, and an
  Ask panel that explains or fixes the words you select.
- **Listening:** English translations read aloud, by a voice on your device
  that works offline, or by one from OpenRouter or Venice.
- **Review and editing:** notes on doubtful passages, edits by hand, and an
  assistant whose changes you approve first.
- **A library:** series, shelves, a translation queue, and a chat that finds
  novels to read.
- **Export and backup:** EPUB (also with the original text), plain text or
  Markdown, and a backup of all your data.

## Privacy and cost

Your books, translations and API keys stay on your device, and the app works
without an account. Text to translate goes straight from your device to the
AI provider you chose, which charges you for it.

Sync between devices is optional and paid. Books and translations are
encrypted on your device before they are uploaded.

## Building it yourself

You need the Flutter SDK (stable channel) and the tools of the platform you
build for. The shared packages it uses are fetched from their own
repositories by `flutter pub get`.

```bash
flutter pub get
flutter run -d linux --dart-define-from-file=cloud.json
# or: flutter run -d windows --dart-define-from-file=cloud.json
```

`cloud.json` names the anttila.dev cloud (its publishable key only); without
it the build has no sync. To try the app without an API key or any cost,
search for Fake AI in the provider list: it answers on the device.

[CONTRIBUTING.md](CONTRIBUTING.md) covers the builds and checks, and
[technical_architecture.md](technical_architecture.md) how the app works
inside.

## Bugs and ideas

[Open an issue](https://github.com/justusanttila/honyakuai/issues/new/choose),
or write to [support@anttila.dev](mailto:support@anttila.dev). Security
problems go the private way described in [SECURITY.md](SECURITY.md).

## License

Honyaku AI is licensed under the Functional Source License 1.1 with the Apache 2.0 future license (FSL-1.1-ALv2): see [LICENSE.md](LICENSE.md). Each version becomes Apache 2.0 two years after its release.
