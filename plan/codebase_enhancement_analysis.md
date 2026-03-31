# Codebase Enhancement Analysis

Date: 2026-03-30

## Scope Reviewed

- App architecture docs: `README.md`, `technical_architecture.md`, `long_file_split_plan.md`
- Core translation and EPUB flow under `lib/features/translation` and `lib/features/epub`
- AI/provider and persistence layers under `lib/features/ai`, `lib/core/database`, and `lib/features/translation/data/repositories`
- Settings and cross-cutting services under `lib/features/settings` and `lib/services`
- Existing tests under `test/`

## Current Strengths

- Clear feature-based folder organization and Riverpod-driven dependency wiring.
- Robust provider support (OpenAI-compatible + Anthropic + local fake provider).
- Persisted translation progress and reset controls at chapter/batch levels.
- Practical split progress on large files (P0-P2) with facades now in place.
- Useful test coverage for core translation parsing and batch building scenarios.

## Priority Backlog (Recommended)

| Priority | Area         | Recommendation                                                          | Why It Matters                                        | Effort | Impact      |
| -------- | ------------ | ----------------------------------------------------------------------- | ----------------------------------------------------- | ------ | ----------- |
| High     | Performance  | Move EPUB parse + batch build to an isolate                             | Prevents UI stalls on large EPUBs                     | M      | High        |
| High     | Data Access  | Replace N+1 repository loops with DAO join queries                      | Reduces DB round-trips and latency                    | M      | High        |
| High     | Robustness   | Introduce strict response schema validation for AI envelopes            | Prevents silent malformed output propagation          | M      | High        |
| High     | Privacy      | Add log redaction policy for prompts/content and API responses          | Avoids leaking user/source text into logs             | S      | High        |
| Medium   | Architecture | Transition `part` implementation files to dedicated internal classes    | Improves ownership and testability boundaries         | M-L    | Medium-High |
| Medium   | Reliability  | Add retry budgets + provider-specific backoff/jitter strategy           | Stabilizes long-running translations under API issues | M      | Medium-High |
| Medium   | Testing      | Add targeted tests for repository, XHTML builder, and settings sections | Prevents regressions in newly split P2 modules        | M      | Medium-High |
| Medium   | Typing       | Remove weak `dynamic` usage in orchestration/progress services          | Improves compile-time safety and refactors            | S      | Medium      |
| Medium   | Product      | Add translation memory cache (segment-level reuse)                      | Improves quality consistency and lowers cost          | M-L    | High        |
| Low-Med  | UX           | Add in-app quality review queue (low-confidence batches)                | Better post-translation control                       | M      | Medium      |
| Low-Med  | Cost Control | Add token/cost budget guardrails with auto-stop                         | Prevents unexpected API spend                         | S-M    | Medium      |
| Low-Med  | Recovery     | Add resumable run checkpoints with explicit run IDs                     | Improves crash/restart resilience                     | M      | Medium      |

## Detailed Findings and Suggestions

### 1) Performance and Scalability

Status update (2026-03-30):
- Completed 1.1: EPUB parse/chapter extraction/batch planning now run in a background isolate (`epub_preprocess_isolate.dart`) and are integrated into first-time EPUB import flow.
- Completed 1.2: N+1 query hotspots replaced with join/aggregate queries in repository and junction DAO (`getBatchesForBookWithChapters`, `getFullyTranslatedChapters`, `isChapterFullyTranslated`).
- Completed 1.3: Initial chapter/batch persistence now uses transactional bulk save paths (`saveChaptersBulk`, `saveBatchesBulk`) to reduce round-trips and lock churn.

1. Offload heavy EPUB work to background isolate.
- Relevant files: `lib/features/translation/domain/services/translation_orchestrator.dart`, `lib/features/epub/domain/services/epub_parser.dart`, `lib/features/epub/domain/services/epub_batch_builder.dart`
- Current behavior loads/parses/builds batches on main flow; large books can block UI responsiveness.
- Suggestion: add an isolate-backed pipeline for `EpubReader.readBook` + chapter extraction + batch planning, returning immutable DTOs.

2. Remove N+1 query patterns in repository aggregate reconstruction.
- Relevant file: `lib/features/translation/data/repositories/translation_repository_query_part.dart`
- `getBatchesForBookWithChaptersImpl` loops per batch and performs repeated chapter/junction fetches.
- `getFullyTranslatedChaptersImpl` checks each chapter translation state individually.
- Suggestion: add DAO methods using joins/grouping to fetch all required data in one query pass.

3. Batch DB writes during chapter/batch persistence.
- Relevant files: `lib/features/translation/domain/services/translation_orchestrator_batch_setup_part.dart`, repository write parts.
- Suggestion: prefer transactional batched inserts for chapter + batch + junction creation to reduce IO overhead and lock contention.

### 2) Reliability and Correctness

1. Enforce strict AI response contracts.
- Relevant files: `lib/features/translation/domain/services/translation_engine.dart`, `lib/features/translation/domain/services/translation_engine_markdown_part.dart`, `lib/features/translation/domain/services/translation_engine_metadata_part.dart`
- Current parser includes robust repair heuristics, but a stricter schema guard can reduce edge-case corruption.
- Suggestion: validate against typed response schema before persistence; add explicit error class for contract mismatch.

2. Improve provider retry strategy for long jobs.
- Relevant files: `lib/features/ai/domain/services/ai_service_completion.dart`, translation notifier/orchestrator flow.
- Suggestion: centralize retry policy with capped exponential backoff + jitter by status code and provider capabilities.

3. Introduce deterministic run IDs and resume checkpoints.
- Relevant files: translation state/progress/orchestrator stack.
- Suggestion: persist run metadata (`run_id`, provider/model, batch index, token totals, timestamps) for safer resume and post-mortem diagnostics.

### 3) Security and Privacy

1. Apply log redaction/safe logging mode.
- Relevant files: `lib/features/ai/domain/services/ai_service_completion.dart`, `lib/features/ai/domain/services/ai_service_tool_call.dart`, `lib/services/app_logger.dart`
- Current logs include request/response snippets that may contain source text and sensitive outputs.
- Suggestion: implement a redaction layer and configurable debug mode to avoid storing prompt/content payloads in standard logs.

2. Add optional data-protection mode.
- Relevant modules: settings + storage + export paths.
- Suggestion: optional encrypted local cache/output and secure wipe flows for translation artifacts on user request.

### 4) Architecture and Maintainability

Status update (2026-03-30):
- Completed 4.1: Repository split parts now route through focused internal service objects (`_TranslationRepositoryWriteService`, `_TranslationRepositoryQueryService`, `_TranslationRepositoryResetService`) with explicit ownership boundaries.
- Completed 4.2: Weakly typed signatures were tightened (`List<dynamic>` -> `List<TranslatableChapter>`, removed `dynamic` parameter from progress tracker metrics API).
- Completed 4.3: Map-based repository progress payloads were replaced with typed DTOs (`TranslationProgress`, `BookWithProgress`) and call sites updated.

1. Evolve from `part`-based extraction to internal service objects.
- Relevant files: newly split P1/P2 modules (AI service, repository, orchestrator, batch builder, XHTML builder, settings sections).
- The split reduced file size substantially; next step is clearer ownership boundaries.
- Suggestion: migrate large `*Impl` function groups into focused classes with explicit interfaces and constructor-injected dependencies.

2. Tighten typing and remove weak parameters.
- Relevant files: `lib/features/translation/domain/services/translation_orchestrator_batch_setup_part.dart`, `lib/features/translation/domain/services/translation_progress_tracker.dart`
- Current weak spots include `List<dynamic>` and `dynamic translationRepository`.
- Suggestion: replace with concrete domain types (`List<TranslatableChapter>`, `TranslationRepository`).

3. Standardize operation result types.
- Relevant files: orchestrator/repository return shapes using `Map<String, dynamic>`.
- Suggestion: replace map-based status payloads with typed DTOs for compile-time safety and easier refactoring.

### 5) Testing and Quality Gates

1. Expand test coverage for newly split P2 modules.
- No dedicated tests currently found for:
  - `xhtml_builder*`
  - `translation_repository*`
  - `settings_screen*`
- Suggestion:
  - Unit tests for XHTML normalization/TOC/NCX generation edge cases.
  - Repository tests using in-memory Drift to validate reset/delete/progress semantics.
  - Widget tests for settings sections and provider interactions.

2. Add property-style tests for batch splitting.
- Relevant files: `epub_batch_builder_split_part.dart`, `epub_batch_builder_batching_part.dart`
- Suggestion: assert invariants (no dropped content, deterministic part ordering, separator stability, no accidental duplication).

3. Add integration smoke test for full flow with `fakeai-*`.
- Covers parse -> batch -> translate -> persist -> export path under deterministic fake responses.

## Suggested Feature Additions

1. Translation Memory (TM) cache
- Reuse previously translated segments across batches/books with fuzzy matching.
- Benefits: lower cost, higher consistency, faster runs.

2. Quality review mode
- Queue low-confidence or malformed-response batches for manual review before export.
- Add side-by-side source/translation diff for approvals.

3. Glossary governance enhancements
- Introduce AI-suggested glossary review inbox with accept/reject/bulk actions.
- Add term usage analytics (frequency, conflicts, stale terms).

4. Cost guardrails
- Add preflight and runtime budget limits (`max_tokens`, `max_cost`, `auto_pause_on_limit`).

5. Import/export profile management
- Save named translation profiles (provider/model/temp/language/glossary rules) for repeat jobs.

## 30/60/90 Day Execution Plan

### Next 30 days (high ROI)

- Isolate EPUB parse + batch planning.
- Add repository join queries to eliminate N+1 hotspots.
- Add log redaction and secure logging defaults.
- Add unit tests for XHTML builder and repository reset/progress paths.

### 31-60 days

- Introduce typed response schemas and centralized retry policy.
- Replace remaining weak `dynamic` signatures.
- Add fake-provider end-to-end integration test.

### 61-90 days

- Implement translation memory and glossary review workflow.
- Add run history dashboard with checkpoint/resume diagnostics.
- Introduce cost guardrails + user-configurable budgets.

## Definition of Done for This Backlog

- `flutter analyze` clean
- Existing tests pass
- New tests for touched modules pass
- No public API regressions unless intentionally versioned
- User-visible behavior documented in `README.md` and architecture notes
