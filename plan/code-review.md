# Code Review — HonyakuAI

Date: 2026-03-31

## Scope

Full review of all Dart source under `lib/`, `test/`, and supporting config. 112 source files inspected across core, features (ai, epub, glossary, input, settings, translation), and services layers.

---

## 1. Architecture & Structure

### Strengths

- **Feature-based folder layout** is clear and well-organised. Each feature (`ai`, `epub`, `glossary`, `input`, `settings`, `translation`) follows a consistent `data/domain/presentation` breakdown.
- **Riverpod DI wiring** via `lib/core/providers/` keeps widget code thin and domain services composable.
- **Freezed states** for `TranslationState` give exhaustive pattern matching at compile time.
- **Isolate-based EPUB preprocessing** offloads heavy I/O from the main thread.
- **Streaming translation** with `CancelToken` support allows pause/cancel mid-batch.

### Issues

| ID | Severity | File(s) | Issue | Recommendation |
|----|----------|---------|-------|----------------|
| A1 | Medium | Multiple files | **`_generateBookId` is duplicated 3× verbatim** — in `translation_screen.dart`, `file_input_section.dart`, and `translation_state_provider.dart`. Each copy manually hashes with `djb2`. | Extract to a single utility (e.g. `lib/core/utils/book_id.dart`) and import everywhere. |
| A2 | Medium | `translation_state_notifier.dart` | **Notifier is ~500+ lines** and owns parsing, DB querying, batch orchestration, glossary import, and UI state transitions in one method (`startTranslation`). | Break into smaller use-case methods or delegate more to existing `TranslationOrchestrator`. The notifier should ideally only manage state transitions. |
| A3 | Medium | `translation_orchestrator.dart` + 5 `part` files | **`part`/`part of` pattern** makes navigation difficult and hides dependencies. Each `*_part.dart` file receives the orchestrator as a function parameter rather than being a real class. | Migrate to focused internal classes with constructor-injected dependencies (as noted in existing backlog, still pending). |
| A4 | Low | `translation_engine.dart` + 2 part files | Same `part` pattern. `_parseMarkdownResponseImpl` alone spans ~200 lines. | Extract response parsing and prompt building into dedicated classes. |
| A5 | Low | `ai_service_provider.dart` | **Dual enum for AI providers**: `AIProviderType` in settings_provider and `AIProvider` in ai_service, with a manual `_convertProviderType` bridge. | Unify into a single enum used across the app. |
| A6 | Low | `_parseChapterIndex` | **Duplicated 3 times** (translation_batch.dart, translation_screen.dart, translation_state_notifier.dart) with slightly different regex patterns. | Centralise into a shared utility. |

---

## 2. Security & Privacy

| ID | Severity | File(s) | Issue | Recommendation |
|----|----------|---------|-------|----------------|
| S1 | High | `ai_service_completion.dart` L155-157 | **Full API request body logged** (`AppLogger().d('API CALL: ...')`), including the entire system prompt with source novel text. Similarly, full responses are logged. In production, this leaks user content to logs. | Add a configurable log-redaction mode. In production/release builds, truncate or omit prompt/response payloads. At minimum, never log the full `systemPrompt`. |
| S2 | High | `http_client_service.dart`, `_LoggingInterceptor` | **Dio interceptor logs full request data and response data** unconditionally, including API keys present in headers. | Redact `Authorization` and `x-api-key` headers before logging. Add a `sensitiveMode` flag. |
| S3 | Medium | `ai_service_model_fetch.dart` L64-65 | **Full model-list API response is logged** (`AppLogger().d('API MODELS RESPONSE: ${jsonEncode(data)}')`). For providers like OpenRouter this can be huge. | Log only a count or summary. |
| S4 | Medium | `settings_service.dart` | API key stored via `FlutterSecureStorage` — good. But other settings (model, provider, file paths) are in plain `SharedPreferences`. File paths may reveal user directory structure. | Acceptable trade-off, but document that file paths are stored unencrypted, and consider clearing on uninstall. |
| S5 | Low | `app_database.dart` | SQLite database file at `getApplicationSupportDirectory()` is unencrypted. Contains full original and translated text. | For sensitive source material, consider optional SQLCipher encryption (via `encrypted_drift`). |

---

## 3. Error Handling & Robustness

| ID | Severity | File(s) | Issue | Recommendation |
|----|----------|---------|-------|----------------|
| E1 | High | `_parseOpenAIStreamChunk`, `_parseAnthropicStreamChunk` | **Silent catch-all**: `catch (_) { // Skip malformed JSON }`. If the entire stream returns malformed data, the user gets a silent empty result. | Count consecutive parse failures; if a threshold is breached, surface an error to the user. |
| E2 | High | `translation_engine_markdown_part.dart` last `catch (e)` | After failing to parse the AI response, returns an **empty `TranslationResult`** — no HTML, no error data. Callers then silently persist empty text and mark the batch as translated. | Return a result type that distinguishes "translated but empty" from "parse failure". Do not persist empty translations. |
| E3 | Medium | `translateMetadataBatchImpl` L36 | `translatedMetadata['title']!` — **force-unwrap** on a dynamic map that could contain a null value if the AI returns malformed JSON. | Use `translatedMetadata['title'] as String? ?? originalTitle`. |
| E4 | Medium | `translation_state_notifier.dart` | **Retry logic** uses a flat 400ms × attempt delay with max 3 attempts. No jitter, no exponential backoff, no differentiation by error type (rate-limit vs server error vs malformed response). | Use exponential backoff with jitter. For 429 errors, respect `Retry-After` header if present. Don't retry on 4xx client errors. |
| E5 | Medium | `fake_ai_generator.dart` L73-85 | **`jsonDecode` on a substring of the prompt** starting from the first `{`. If the prompt contains JSON-like text before the actual envelope, the wrong object may be parsed. | Use a more targeted extraction (e.g. find the last `{...}` block or use the same `_extractTopLevelJsonObjects` approach). |
| E6 | Low | `fetchModelsFromEndpoint` / `fetchModelsFromLocalEndpoint` | Creates a **new `HttpClientService()` per call** instead of reusing the one from the DI graph. This means the Dio interceptors (logging, retry) are duplicated. | Accept `HttpClientService` as a parameter, or fetch from a global/provider. |
| E7 | Low | `translation_progress_tracker.dart` | `getSessionMetrics()` is declared `Future<SessionMetrics>` but contains no async work — it's synchronous. | Remove `async`/`Future` or make it consistent with actual async needs. |

---

## 4. Performance

| ID | Severity | File(s) | Issue | Recommendation |
|----|----------|---------|-------|----------------|
| P1 | Medium | `translation_state_notifier.dart` | In `startTranslation`, after saving chapters and batches to DB, the code **immediately re-queries all chapters** and then **reconstructs all batches** from DB. This round-trip is unnecessary on first import — the just-saved objects could be reused directly. | Only re-query chapters/batches when resuming an existing book, not on fresh import. |
| P2 | Medium | `_reconstructBatchesFromDatabase` | For each batch, calls `getChaptersForBatch(batch.id)` in a loop — potential **N+1 query pattern** if the DB has many batches. | Fetch all junction data in one query, then partition in memory. |
| P3 | Low | `TranslationEngine._tokenEncoderCache` | Token encoder cache is per-encoding-name string. The `_countTokens` method is called twice per batch (input + output). The cache is fine, but the `tiktoken` initialization can block the first call. | Consider warming the cache at app startup or in the isolate. |
| P4 | Low | `markdownToXhtml` / `htmlToMarkdown` conversions | These run synchronously on the main isolate during batch translation. For very large chapters, they could cause brief UI jank. | Consider running conversions in the translation isolate as well. |
| P5 | Low | `translation_screen.dart` | `useMemoized` for `_groupChaptersByBatch` is correct, but the dependency array `[batches.value, selectedChapters.value, selectedMetadata.value]` uses object identity — `Set<int>` and `List<TranslationBatch>` don't have value equality, so the memo may recompute more often than intended. | Use a custom equality check or sort-and-join key. |

---

## 5. Code Quality & Maintainability

| ID | Severity | File(s) | Issue | Recommendation |
|----|----------|---------|-------|----------------|
| Q1 | Medium | `settings_provider.dart` | **~350 lines of boilerplate**: every setting follows the same pattern (StateProvider + FutureProvider initializer + microtask set). Highly repetitive. | Create a generic `PersistentSetting<T>` helper that handles load/save/auto-save for any setting. |
| Q2 | Medium | `GlossaryEntry` model | The class has `reading` and `partOfSpeech` fields that were dropped from the DB in migration 12. They exist only in the model class. | Remove unused fields from the model, or if they're still needed for YAML import, document their purpose. |
| Q3 | Medium | `translation_orchestrator_batch_execution_part.dart` | The function `translateBatchImpl` is **~250 lines** and mixes glossary management, DB queries, batch splitting, and AI calls. | Extract glossary persistence into a dedicated `GlossaryIntegrationService`. |
| Q4 | Low | `GlossaryMatcher.parseJapaneseName` | Contains a hard-coded `commonFamilyNames` set with ~27 entries and a comment "in production, this could be a database". The heuristic splits names at midpoint if not found. | Either expand the dictionary significantly, use a proper NLP/dictionary approach, or document the limitations clearly and test edge cases. |
| Q5 | Low | `http_client_service.dart` | **300-second timeouts** for connect/receive/send. This is extremely generous and could cause the UI to hang for 5 minutes on a dead connection. | Reduce connect timeout to 30s. Keep receive timeout high only for streaming requests. |
| Q6 | Low | `TranslationSession` | Uses mutable fields (`completedBatches`, `isPaused`, `isCancelled`), `Map<String, String>`, and `List<dynamic>`. This is the only model that isn't immutable. | Make it immutable with copyWith, or at least type `glossaryEntries` as `List<GlossaryEntry>`. |
| Q7 | Low | `ai_service_completion.dart` L169-199 | **Chain of null-check exceptions** for OpenAI response parsing (`data['choices'] == null`, `data['choices'].isEmpty`, etc.) — 6 sequential checks, each throwing a different message. | Use a structured response parser: deserialize into a typed class and let it throw a single descriptive error. |
| Q8 | Low | `epub_exporter.dart.bak` | **Backup file committed** to the repo. | Delete or add to `.gitignore`. |

---

## 6. Testing

### Current State

| Test file | Coverage area |
|-----------|--------------|
| `ai_service_test.dart` | AIService completion calls (mocked HTTP) |
| `epub_batch_builder_test.dart` | Batch builder split logic, one-chapter-per-batch mode |
| `fake_ai_generator_test.dart` | FakeAI response generation |
| `html_processor_test.dart` | HTML repair, void-element self-closing, markdown converter |
| `input_style_registry_test.dart` | Input format detection |
| `syosetu_html_parser_test.dart` | Syosetu HTML parsing |
| `translation_engine_json_repair_test.dart` | JSON repair and markdown response parsing |
| `translation_state_start_translation_test.dart` | Translation state transitions |

### Gaps

| Gap | Impact | Recommendation |
|-----|--------|----------------|
| **No repository tests** | DB reset/progress/query logic is untested. Migration bugs can silently corrupt data. | Add in-memory Drift tests for `TranslationRepository` (write, query, reset paths). |
| **No XHTML builder tests** | Export could produce invalid EPUB XHTML without detection. | Unit tests for `XhtmlBuilder` (cover, nav, NCX, chapter document generation). |
| **No glossary matcher tests** | Capitalization fix and name matching may regress undetected. | Test `fixCapitalizationInTranslation` and `findMatches` with Japanese/English inputs. |
| **No integration/smoke test** | Full translate-to-export pipeline is untested end-to-end. | Add a fakeai-powered integration test: load EPUB → batch → translate → export → validate EPUB structure. |
| **No widget tests for settings** | Settings screen sections are untested. | Widget tests for AI section (provider/model/key selection) and data section (DB maintenance). |
| **No stream parsing edge-case tests** | Malformed SSE chunks could silently produce empty output. | Test `_parseOpenAIStreamChunk` and `_parseAnthropicStreamChunk` with truncated, multi-line, and malformed data lines. |

---

## 7. Configuration & Build

| ID | Issue | Recommendation |
|----|-------|----------------|
| C1 | `analysis_options.yaml` uses `flutter_lints` which is deprecated — replaced by `flutter_lints` → `lints` → `very_good_analysis` chain. | Upgrade to latest `flutter_lints` or switch to `very_good_analysis` for stricter rules. |
| C2 | No CI/CD configuration found (no GitHub Actions, no `Makefile`). | Add a basic CI pipeline: `flutter analyze`, `flutter test`, build artifacts. |
| C3 | `build.yaml` exists but its contents were not reviewed — ensure code-gen options are correct after Drift/Freezed version bumps. | Validate `build.yaml` targets match current generator versions. |
| C4 | `pubspec.yaml` includes `encrypt: ^5.0.1` but no usage found in the codebase. | Remove unused dependency. |

---

## Summary of High-Priority Items

1. **Log redaction** (S1, S2) — production logs must not contain source text, API keys, or full prompts.
2. **Empty-result propagation** (E2) — parse failures silently persist empty translations; users lose progress without knowing.
3. **`_generateBookId` duplication** (A1) — trivial fix, high consistency benefit.
4. **Stream parse silent failures** (E1) — could produce silently truncated translations.
5. **Missing repository/integration tests** — highest-risk untested code paths.
