# Comprehensive App Review — HonyakuAI

Date: 2026-03-31

---

## 1. Executive Summary

HonyakuAI is a Flutter desktop application for translating Japanese EPUB novels into English using LLM providers. It supports 7 AI backends (OpenAI, Anthropic, Venice, OpenRouter, Grok, KoboldCPP, FakeAI), persistent translation progress via SQLite, glossary management, and EPUB/plain-text export.

**Overall assessment**: The app is functional and well-architected for its current scope. The translation pipeline — from EPUB parsing through Markdown conversion, AI translation, JSON repair, and EPUB reconstruction — is sophisticated and battle-tested with multiple fallback paths. The codebase has grown organically and would benefit from consolidation of duplicated patterns, improved test coverage, and production-hardening of logging and error handling.

**Maturity level**: Late alpha / early beta. Core functionality works reliably, but production readiness requires security hardening (log redaction), improved error propagation, and broader test coverage.

---

## 2. Feature Inventory & Assessment

### 2.1 AI Provider Integration

| Aspect | Rating | Notes |
|--------|--------|-------|
| Provider variety | ★★★★★ | 7 providers including local (KoboldCPP) and test (FakeAI) |
| Streaming support | ★★★★☆ | All providers support streaming; SSE parsing is solid |
| Model fetching | ★★★★☆ | Auto-fetch on startup with fallback; Anthropic models are hardcoded (acceptable) |
| Error handling | ★★★☆☆ | Good HTTP-level error mapping; stream parse failures are silent |
| Configuration UX | ★★★★☆ | Provider/model/key/temperature all persistent; auto-save; validation messages |

**Standout**: The `FakeAI` provider is excellent for testing — it generates structurally-correct fake translations that exercise the full parse/persist/export pipeline without API costs.

**Gap**: No support for function/tool calling beyond Grok. As more providers add this capability, it could improve response structure for translation.

---

### 2.2 Translation Pipeline

| Aspect | Rating | Notes |
|--------|--------|-------|
| HTML→Markdown→AI→Markdown→XHTML flow | ★★★★★ | Clever design: reduces token count, avoids AI mangling XHTML attributes |
| Multi-page batch handling | ★★★★☆ | PAGE_SEPARATOR comments, page envelope JSON, fallback paths |
| JSON response repair | ★★★★★ | Multiple repair strategies: `json_repair_flutter`, regex normalization, extraction of best JSON object from response, malformed key/quote fixing |
| Glossary injection | ★★★★☆ | Per-batch filtering reduces prompt size; ・-separated name matching is smart |
| Chapter title translation | ★★★★☆ | Metadata batch translates all titles in one call; individual fallback |
| Cancel/resume support | ★★★★☆ | CancelToken propagation through stream; batch-level resume; failed batch tracking |
| Retry logic | ★★★☆☆ | 3 attempts with linear backoff; no differentiation by error type |

**Standout**: The JSON repair pipeline is remarkably robust. It handles common LLM failure modes: escaped newlines, missing keys, extra wrapper objects, `content:` vs `content` key corruption, and multi-object responses.

**Gap**: No translation memory; each retranslation run re-sends the entire batch. The `overallSummary` and `priorChapterSummaries` are always empty strings — the story context feature appears to be scaffolded but not implemented.

---

### 2.3 EPUB Processing

| Aspect | Rating | Notes |
|--------|--------|-------|
| Parsing | ★★★★☆ | Spine-ordered extraction; front matter separation; image placeholder system |
| Batch building | ★★★★☆ | Character-count heuristic with split-part isolation; configurable min/max |
| Export | ★★★★☆ | Full EPUB3 reconstruction with NCX fallback; cover, nav, CSS, images |
| Isolate preprocessing | ★★★★★ | Heavy EPUB work runs off main thread; prevents UI stutter |
| Plain text export | ★★★☆☆ | Functional but basic; not exposed in UI |

**Standout**: The image placeholder system (`{{IMG:N}}`) survives the entire HTML→Markdown→AI→Markdown→XHTML round-trip and is correctly restored in export.

**Gap**: No user control over batch boundaries. Large chapters are auto-split into parts, which can cut mid-paragraph. No visual indicator of where splits occur.

---

### 2.4 Glossary System

| Aspect | Rating | Notes |
|--------|--------|-------|
| YAML import/export | ★★★★☆ | Clean format; auto-import on file selection |
| In-app editor | ★★★★☆ | CRUD operations; term/preferred_en/notes/priority fields |
| AI-generated entries | ★★★★★ | Smart merge logic: dedup, upgrade partial→full names, merge notes |
| System honorifics | ★★★★☆ | Seeded on DB creation; migration adds new ones |
| Glossary matching | ★★★★☆ | ・-separated name component matching; alias support |
| Capitalization fix | ★★★☆☆ | Post-processing fixes case; limited to known glossary terms |

**Standout**: The AI-generated glossary integration is well-designed. It deduplicates, merges notes, upgrades partial names (e.g. "野中" → "野中・柚希"), and avoids re-saving unchanged terms.

**Gap**: No search/filter in the glossary editor. No review workflow for AI-generated entries. No usage frequency tracking.

---

### 2.5 User Interface

| Aspect | Rating | Notes |
|--------|--------|-------|
| Layout | ★★★☆☆ | Single-screen design; all sections in one scrollable column |
| Responsive design | ★★★★☆ | Action buttons use LayoutBuilder for 3 breakpoints |
| Chapter selection | ★★★★☆ | Status badges, select all/none, metadata toggle |
| Progress display | ★★★★☆ | Real-time batch counter, elapsed timer, completion card with token stats |
| Error display | ★★★☆☆ | Error card with message; no actionable recovery suggestions |
| Theming | ★★★☆☆ | System theme (light/dark); dark completion card is custom-styled |
| Settings | ★★★★☆ | Separate settings screen with AI, translation, and data sections |

**Standout**: The completion summary card (with token counts, duration, stopped/completed status) gives excellent post-run visibility.

**Gap**: No preview of translations. No way to view results without exporting. No keyboard shortcuts. The single-screen layout gets tall with many chapters.

---

### 2.6 Data Persistence

| Aspect | Rating | Notes |
|--------|--------|-------|
| Schema design | ★★★★☆ | Normalized: books, chapters, batches, junction, glossary; 14 schema versions |
| Migrations | ★★★★☆ | Incremental migrations with appropriate data cleanup (dedup, table drops) |
| Bulk operations | ★★★★☆ | `saveChaptersBulk`, `saveBatchesBulk` with transactions |
| Reset controls | ★★★★☆ | Chapter-level, metadata-only, and full-book reset |
| API key storage | ★★★★★ | FlutterSecureStorage for API keys; SharedPreferences for non-sensitive settings |

**Standout**: The chapter↔batch junction table enables fine-grained tracking of which chapters are in which batches, including split-part tracking.

**Gap**: DB is unencrypted; contains full source and translated text. No run history persisted.

---

## 3. Architecture Assessment

### Dependency Graph

```
main.dart
  └─ ProviderScope (Riverpod)
       ├─ core/providers/ (DI wiring)
       │    ├─ settings_provider.dart (all app settings as StateProviders)
       │    ├─ ai_service_provider.dart (AIService + model fetching)
       │    ├─ database_provider.dart (AppDatabase singleton)
       │    ├─ translation_providers.dart (orchestrator, use cases)
       │    └─ service_providers.dart (HTTP client, logger)
       │
       ├─ features/translation/presentation/
       │    ├─ TranslationScreen (main widget)
       │    ├─ TranslationStateNotifier (state machine)
       │    └─ widgets/ (chapter selection, file input, actions, progress)
       │
       ├─ features/translation/domain/services/
       │    ├─ TranslationOrchestrator (coordination)
       │    ├─ TranslationEngine (prompt building, AI call, response parsing)
       │    ├─ MarkdownConverter (HTML↔Markdown)
       │    └─ TranslationProgressTracker (session state)
       │
       ├─ features/epub/domain/services/
       │    ├─ EpubParser (EPUB reading, chapter extraction)
       │    ├─ EpubBatchBuilder (batch splitting logic)
       │    ├─ EpubExporterRefactored (EPUB/plain-text output)
       │    └─ XhtmlBuilder (XHTML document generation)
       │
       ├─ features/glossary/
       │    ├─ GlossaryRepository (DB + YAML I/O)
       │    └─ GlossaryEditorDialog (UI)
       │
       └─ services/ (shared utilities)
            ├─ AppLogger
            ├─ HttpClientService
            ├─ GlossaryMatcher
            ├─ CostEstimator
            └─ SettingsService
```

### Strengths

1. **Clear separation of concerns**: Presentation → Domain → Data boundaries are well-defined.
2. **Riverpod DI**: Enables testability and avoids global state (except the AppDatabase singleton, which is documented).
3. **Use case pattern**: `StartTranslationUsecase`, `PauseTranslationUsecase`, `ExportTranslationUsecase` provide clean entry points.
4. **Freezed states**: `TranslationState` gives exhaustive matching at compile time.

### Weaknesses

1. **`TranslationStateNotifier` is a God object**: 500+ lines encompassing parsing, DB operations, batch management, glossary import, and state transitions. This is the biggest architectural debt.
2. **`part`-based code splitting**: While files are reasonably sized, the `part`/`part of` pattern obscures the real dependency graph. Functions in part files receive the parent class as a parameter, which is an antipattern.
3. **Duplicated utilities**: `_generateBookId` (3 copies), `_parseChapterIndex` (3 copies), provider enum conversion.
4. **Settings boilerplate**: Each setting is 3 providers (value, initializer, auto-save listener). The pattern repeats identically 8 times.

---

## 4. Translation Quality Factors

### What the App Does Well for Translation Quality

1. **Glossary injection**: Filtering only relevant terms per batch reduces AI cognitive load and improves consistency.
2. **Chapter title context**: Translated chapter titles are passed to the batch system prompt, helping the AI maintain naming consistency.
3. **Prior summaries scaffolding**: The data flow supports passing chapter summaries to later batches (though currently unused).
4. **Markdown conversion**: Sending Markdown instead of raw XHTML reduces token count by ~30% and eliminates HTML attribute mangling.
5. **Honorific preservation**: The system prompt explicitly instructs the AI to preserve Japanese honorifics on names.
6. **Post-translation glossary matching**: `GlossaryMatcher.fixCapitalizationInTranslation` ensures consistent capitalization of known terms.

### What Could Improve Translation Quality

1. **Story context is empty**: `overallSummary` and `priorChapterSummaries` are always passed as empty strings. Implementing rolling summaries (AI generates a summary after each batch) would significantly improve consistency in character voice, plot references, and pronoun resolution.
2. **No translation memory**: Retranslation has no reference to prior translations, leading to inconsistency.
3. **Temperature is global**: Some content (dialogue-heavy) benefits from higher creativity; exposition benefits from lower temperature. Per-batch or per-content-type temperature would help.
4. **No quality feedback loop**: The app doesn't use quality scores, untranslated-span counts, or user edits to improve future translations.
5. **Limited Japanese text analysis**: The `japaneseRegexPattern` catches CJK characters but doesn't distinguish between Japanese and Chinese characters, which matters for mixed-language content.

---

## 5. Comparison with Similar Tools

| Feature | HonyakuAI | Sugoi Translator | EPUB-GPT | Machine-Assisted Translation Tools |
|---------|-----------|-------------------|----------|-------------------------------------|
| EPUB support | ★★★★★ | ★★★☆☆ | ★★★★★ | ★★☆☆☆ |
| Glossary | ★★★★★ | ★★☆☆☆ | ★☆☆☆☆ | ★★★★★ |
| Multi-provider | ★★★★★ | ★☆☆☆☆ | ★★★☆☆ | ★★☆☆☆ |
| Streaming | ★★★★★ | ☆☆☆☆☆ | ★★★★☆ | ★★★☆☆ |
| Preview/QA | ★☆☆☆☆ | ★★★☆☆ | ★★☆☆☆ | ★★★★★ |
| Translation Memory | ☆☆☆☆☆ | ☆☆☆☆☆ | ☆☆☆☆☆ | ★★★★★ |
| Multi-language | ☆☆☆☆☆ | ★★★★☆ | ★★★☆☆ | ★★★★★ |

HonyakuAI's key differentiator is the combination of robust EPUB handling + multi-provider support + intelligent glossary integration. The biggest competitive gap is the lack of a preview/QA workflow and translation memory.

---

## 6. Technical Debt Inventory

| Area | Debt Level | Description | Remediation |
|------|-----------|-------------|-------------|
| State notifier size | High | 500+ line God object | Break into focused state handlers |
| Duplicated utilities | Medium | 3x bookId, 3x chapterIndex parsing | Extract to shared utils |
| Setting boilerplate | Medium | 8× identical pattern | Generic setting helper |
| `part` files | Medium | 7 files use `part of` pattern | Migrate to real classes |
| Dual provider enum | Low | `AIProviderType` + `AIProvider` | Unify |
| Unused fields | Low | `GlossaryEntry.reading`, `.partOfSpeech` | Remove |
| Unused dependency | Low | `encrypt` package in pubspec | Remove |
| Backup file | Low | `epub_exporter.dart.bak` committed | Delete |

---

## 7. Risk Assessment

| Risk | Likelihood | Impact | Mitigation |
|------|-----------|--------|------------|
| API key leak via logs | High (always logs) | High | Implement log redaction (S1, S2) |
| Silent empty translations | Medium | High | Error-typed results, not empty strings (E2) |
| Data loss on DB corruption | Low | High | Add DB backup/export feature |
| Cost overrun | Medium | Medium | Implement cost guardrails (Feature 1.2) |
| Provider API changes | Medium | Medium | Abstract response parsing per provider |
| Large EPUB OOM | Low | Medium | Streaming parse, memory limits |
| Migration regression | Low | Medium | Add migration tests |

---

## 8. Recommendations Summary

### Immediate (next sprint)

1. **Log redaction** — Stop logging full prompts, responses, and API keys.
2. **Fix empty-result propagation** — Never persist empty translations as "completed".
3. **Deduplicate utilities** — Extract `_generateBookId` and `_parseChapterIndex`.
4. **Add repository tests** — In-memory Drift tests for write/query/reset paths.
5. **Remove unused dependencies** — `encrypt` package, `.bak` file.

### Short-term (1-2 months)

6. **Cost guardrails** — Pre-flight estimate dialog, runtime budget, auto-pause.
7. **Quality confidence scoring** — Score each batch and surface problems in UI.
8. **Custom system prompt additions** — Per-book custom instructions.
9. **Break up TranslationStateNotifier** — Delegate DB/batch/glossary logic.
10. **Integration smoke test** — Full pipeline test with FakeAI.

### Medium-term (2-4 months)

11. **Translation Memory** — Segment-level cache for retranslation efficiency.
12. **Side-by-side preview** — Source/translation comparison with inline editing.
13. **Story context summaries** — Rolling chapter summaries for AI context.
14. **Glossary review inbox** — Approve/reject AI-generated glossary entries.
15. **Run history dashboard** — Persist and display past translation run statistics.

### Long-term (4+ months)

16. **Multi-language support** — Parameterise for CN→EN, KR→EN.
17. **Parallel batch translation** — Configurable concurrency.
18. **Plugin system for AI providers** — User-extensible provider configuration.

---

## Appendix: File Statistics

| Metric | Count |
|--------|-------|
| Total Dart source files | 112 |
| Test files | 9 |
| Lines of code (estimated) | ~15,000 |
| DB schema version | 14 |
| AI providers | 7 |
| Dependencies | 25 |
| Dev dependencies | 7 |
