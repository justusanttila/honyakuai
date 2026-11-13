# HonyakuAI

HonyakuAI is a Flutter desktop app for translating Japanese EPUB novels into English using LLM providers, with persistent translation progress, glossary tooling, and EPUB export.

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
- Chapter/batch reset controls for reruns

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
- Platform toolchain for your target desktop OS

### Run

```bash
flutter pub get
flutter run -d linux
# or: flutter run -d windows
```

### Quality checks

```bash
flutter analyze
flutter test
```

## Notes

- `fakeai-*` models are useful for local UI/flow testing without API cost.
- API keys are not required for `KoboldCPP` and `fakeai` providers.
