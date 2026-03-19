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

### Structured Paragraph Extraction and Injection

The core translation approach uses **paragraph-by-ID mapping** to maintain structural integrity:

**Extraction** (`ParagraphExtractor.extract`):
- Regex-matches all `<p>` tags in chapter HTML
- Skips image-only paragraphs (`{{IMG:N}}` placeholders) and spacer paragraphs (`<p><br/></p>`)
- Strips HTML tags but preserves `<a href>` links for accurate translation
- Assigns stable sequential IDs: `p0`, `p1`, etc.
- For multi-chapter batches, prefixes chapter index: `c0_p0`, `c1_p0`, etc.

**Translation via Structured Output**:
- Combines all batch paragraphs into a single JSON payload
- Uses Grok **function calling** with structured output schema
- Each paragraph includes `id` and `text` (plain text with preserved links)
- AI returns translations in same one-to-one mapping format

**Injection** (`ParagraphExtractor.inject`):
- Matches extracted translation IDs back to original `<p>` elements
- Preserves all paragraph attributes (class, id, data-*)
- Replaces inner text while keeping `<em>`, `<strong>`, `<sup>`, `<br/>`, `<i>`, `<b>` formatting
- **Removes paragraphs with no translation** (instead of keeping originals) to handle merged-paragraph errors from AI
- Returns fully reconstructed HTML with same structure as input

### Glossary Filtering and Response Handling

`TranslationEngine` handles batch-specific optimizations and response processing:

**Pre-translation Glossary Filtering**:
- Combines all Japanese text from paragraphs in the batch
- Calls `filterRelevantGlossary()` to scan and match only terms actually present
- Uses `GlossaryMatcher` for intelligent term matching (aliases, name components)
- Keeps English-only suggestions (glossary entries with no Japanese term)
- **Result**: Only relevant glossary entries are included in system prompt, reducing token usage and AI cognitive load

**System Prompt Construction**:
- Builds glossary table with filtered entries
- Includes prior chapter summaries and overall story context
- Embeds translation rules (honorific preservation, formatting specs, etc.)
- Specifies strict one-to-one paragraph mapping requirement

**Response Processing**:
- Extracts JSON from Grok function call output
- Attempts direct JSON parsing; if it fails, uses `json_repair_flutter` library
- **Cleans malformed responses**: Removes stray JSON artifacts like `},{` and `}{` patterns that leak from streaming or repair attempts
- Normalizes `PAGE_SEPARATOR` comment markers that may have been corrupted during streaming
- Validates paragraph ID mapping and logs warnings for unexpected/missing IDs

**Post-translation Glossary Integration**:
- Extracts new glossary suggestions from AI response
- Persists new entries for future reuse
- Applies glossary-aware capitalization fixes to final translation output

### Content Preprocessing

- Strips ruby markup (`<ruby>base<rt>reading</rt></ruby>`) before translation, as it confuses AI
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
