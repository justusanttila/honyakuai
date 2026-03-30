# Technical Architecture

This document describes the current internal architecture of HonyakuAI.

## 1. Runtime Stack

- **UI framework**: Flutter
- **State management**: Riverpod + Hooks
- **Persistence**: Drift (SQLite)
- **Network client**: Dio
- **EPUB processing**: `epubx`

## 2. High-Level Module Layout

- `lib/main.dart`
  - App bootstrap, SharedPreferences initialization, ProviderScope wiring.
- `lib/core/`
  - Cross-cutting providers, constants, and database setup.
- `lib/features/ai/`
  - AI provider abstraction and provider-specific request/stream handling.
- `lib/features/translation/`
  - Translation domain logic, orchestration, UI state, and screens/widgets.
- `lib/features/epub/`
  - EPUB parsing, batching, XHTML composition, and EPUB packaging/export helpers.
- `lib/features/glossary/`
  - Glossary domain models, YAML conversion, persistence, and UI editor.
- `lib/services/`
  - Shared utilities (logging, HTTP service wrapper, matching helpers, settings service).

## 3. UI and State Flow

### Entry

- `main()` initializes Flutter bindings and `SharedPreferences`.
- `TranslatorApp` watches settings/model initialization providers and auto model fetch.
- `TranslationScreen` is the main shell.

### Main screen composition

`TranslationScreen` composes:

1. AI configuration (provider/model/API key)
2. File input section (EPUB + optional YAML)
3. Batch/chapter selection
4. Cost estimate panel
5. Progress indicator
6. Action buttons (start/pause/resume/cancel/export)

### Primary state notifier

- `TranslationStateNotifier` (`translation_state_provider.dart`) owns translation lifecycle transitions:
  - idle → loading → translating → paused/completed/error
- Uses `TranslationOrchestrator` for domain operations and `TranslationProgressTracker` for progress bookkeeping.

## 4. Translation Pipeline (Domain)

### Orchestration

`TranslationOrchestrator` coordinates end-to-end flow:

1. Load EPUB (`EpubReader.readBook`)
2. Extract metadata
3. Parse chapters and build translation batches (`EpubPipelineRefactored` + `EpubBatchBuilder`)
4. Persist books/chapters/batches and chapter↔batch junction mapping
5. Translate metadata batch (optional)
6. Translate selected content batches
7. Parse AI response and persist translated text, summaries, and glossary suggestions

### Markdown Translation Flow

The app now uses a single translation path: **HTML → Markdown → AI → Markdown → XHTML**.

**Preprocessing and conversion**:
- Each chapter body is converted from XHTML/HTML into Markdown with `MarkdownConverter.htmlToMarkdown`.
- Image placeholders (`{{IMG:N}}`) are preserved.
- Multi-page batches use `<!-- PAGE_SEPARATOR -->` to preserve page boundaries.

**AI request/response envelope**:
- Single page: `{"content": "...markdown..."}`
- Multi-page: `{"pages": {"p0": "...", "p1": "..."}}`
- AI is instructed to return the same envelope plus optional `glossary_entries`.

**Postprocessing**:
- `TranslationEngine.parseMarkdownResponse` handles malformed JSON variants, normalizes common model artifacts, and validates page envelopes.
- Markdown is converted back to XHTML with `MarkdownConverter.markdownToXhtml`.
- Preserved pages (image-only/empty-content pages) are restored from originals.

### Glossary Filtering and Response Handling

`TranslationEngine` handles batch-specific optimizations and response processing:

**Pre-translation Glossary Filtering**:
- Combines all Japanese text from batch chapter content
- Calls `filterRelevantGlossary()` to scan and match only terms actually present
- Uses `GlossaryMatcher` for intelligent term matching (aliases, name components)
- Keeps English-only suggestions (glossary entries with no Japanese term)
- **Result**: Only relevant glossary entries are included in system prompt, reducing token usage and AI cognitive load

**System Prompt Construction**:
- Builds glossary table with filtered entries
- Includes prior chapter summaries and overall story context
- Embeds Markdown-specific translation rules (format preservation, placeholder handling)

**Response Processing**:
- Extracts JSON from streamed model output
- Attempts direct JSON parsing; if it fails, uses `json_repair_flutter` library
- **Cleans malformed responses**: Normalizes malformed keys, over-escaped quotes, and common envelope corruption patterns
- Normalizes `PAGE_SEPARATOR` comment markers that may have been corrupted during streaming
- Falls back to original Markdown pages when expected page fields are missing

**Post-translation Glossary Integration**:
- Extracts new glossary suggestions from AI response
- Persists new entries for future reuse
- Applies glossary-aware capitalization fixes to final translation output

### Content Preprocessing

- Removes carriage returns (`\r`) for consistent line handling
- Preserves HTML structure comments like `<!-- PAGE_SEPARATOR -->` for batch boundary marking

## 5. AI Provider Layer

`AIService` provides a unified API:

- `generateCompletion(...)`
- `generateCompletionStream(...)`
- `fetchModels(...)`

Provider support:

- OpenAI-compatible endpoints (OpenAI, Venice, OpenRouter, Grok, KoboldCPP)
- Anthropic message API
- FakeAI local generator for development/testing behavior

`ai_service_provider.dart` binds user-selected settings to concrete `AIService` instances.

## 6. Persistence Model

Database is managed by `AppDatabase` (Drift), with schema versioned migrations.

Core normalized tables:

- `books`
- `chapters`
- `batches`
- `chapter_batch_junction`
- `glossary_entries`
- `book_metadata` (legacy compatibility support)

Key characteristics:

- Translation progress is stored at **batch** level.
- Chapter completion is derived via chapter↔batch junction completion.
- System honorific glossary entries are seeded on database creation.
- Reset operations support chapter-level, metadata-only, and full-book resets.

## 7. Export Path

Export is handled by `ExportTranslationUsecase`:

1. Load translated chapters and metadata from repository
2. Reconstruct chapter export bodies (with batch-aware reconstruction)
3. Merge translated body with HTML structure when needed
4. Rebuild EPUB package (cover/nav/chapters/NCX/CSS/images)
5. Write `.epub` output and mark exported batches

This enables both complete exports and partial exports when translated content exists.

## 8. Glossary Subsystem

- Glossary entries are persisted in Drift.
- YAML import/export is handled through `GlossaryRepository` + `GlossaryYaml`.
- Glossary editor dialog supports CRUD operations.
- Translation responses can contribute AI-suggested glossary entries, which are saved for reuse.

## 9. Dependency Injection Pattern

Riverpod providers in `lib/core/providers/` assemble runtime dependencies:

- settings + persistence providers
- `AIService` provider
- repository providers
- orchestrator/usecase providers

This keeps UI widgets thin and allows domain services to remain testable and composable.
