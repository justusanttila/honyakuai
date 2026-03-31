# Feature Suggestions — HonyakuAI

Date: 2026-03-31

This document proposes new features and enhancements, prioritised by user impact and implementation effort. Each suggestion includes motivation, scope, and a rough implementation sketch.

---

## Tier 1 — High Impact, Achievable Soon

### 1.1 Translation Memory (TM) / Segment Cache

**Problem**: When a user retranslates a batch (e.g. after a glossary update), the entire batch is re-sent to the AI, even if 80% of the paragraphs are unchanged. This wastes tokens and money and introduces inconsistency.

**Proposal**:
- Store a per-paragraph hash → translated-text mapping in a new DB table (`translation_memory`).
- Before sending a batch, check each paragraph against TM. Only send untranslated or changed paragraphs.
- After receiving a translation, update TM entries.
- Offer a "TM match threshold" setting (exact match only, or fuzzy with Levenshtein/token-similarity).

**Benefit**: 30–60% token reduction on retranslation runs; consistency across batches.

**Effort**: Medium (new table, paragraph-level splitting logic, TM lookup before/after AI call).

---

### 1.2 Cost Budget & Guardrails

**Problem**: Users can accidentally burn through their API credits with no warning. There's a cost estimator, but no hard limits.

**Proposal**:
- Add a **pre-flight cost estimate dialog** before starting translation ("This run will use ~X tokens, estimated cost $Y. Proceed?").
- Add a **runtime budget** setting: max tokens per run, max cost per run.
- Auto-pause translation when the budget threshold is hit (with option to continue).
- Show running cost in the progress indicator widget.

**Benefit**: Prevents surprise API bills; gives users confidence to translate large books.

**Effort**: Small-Medium (token counting already exists; add budget check in the batch loop, add settings UI).

---

### 1.3 Side-by-Side Source/Translation Preview

**Problem**: After translation completes, users must export to EPUB and open it in a reader to see results. There's no in-app way to review or compare source vs. translation.

**Proposal**:
- Add a **preview pane** (new tab or split view) showing source and translated text side-by-side per chapter.
- Highlight untranslated Japanese spans (already detected by `findJapaneseSpans`).
- Allow quick in-line editing of translated text with save-to-DB.
- Show glossary matches inline (hover/tooltip to see which glossary entry was applied).

**Benefit**: Dramatically improves QA workflow; reduces export-check-retranslate cycles.

**Effort**: Medium-Large (new screen/widget, DB query for source+translated pairs, inline editor).

---

### 1.4 Translation Quality Confidence Scoring

**Problem**: Some batches translate cleanly; others have malformed JSON responses that required repair, missing pages, or leftover Japanese. Users have no visibility into which batches need attention.

**Proposal**:
- Assign each translated batch a **quality score** (0–100) based on:
  - JSON parse success (direct vs. repaired vs. failed)
  - Remaining untranslated Japanese span count
  - Page completeness (expected pages vs. received pages)
  - Glossary adherence (expected terms present in output)
- Store score in the `batches` table.
- Show a quality badge in the chapter selection UI (green/yellow/red).
- Add a "Review Low-Quality Batches" action that filters the preview to problematic batches.

**Benefit**: Users focus review effort where it matters; reduces missed quality issues.

**Effort**: Medium (scoring logic in `_parseMarkdownResponseImpl`, new DB column, UI badge).

---

### 1.5 Batch-Level Retranslation from Chapter Selection

**Problem**: Currently, retranslating a single batch requires selecting all chapters in that batch and clicking Start. There's no direct "retranslate this batch" button.

**Proposal**:
- Add a context menu or button on each batch/chapter row: "Retranslate Batch".
- When clicked, reset that batch, queue it for immediate retranslation.
- Show a mini-progress indicator for single-batch retranslation.

**Benefit**: Faster iteration on problem batches.

**Effort**: Small (UI button + existing reset + translate infrastructure).

---

## Tier 2 — Medium Impact, Medium Effort

### 2.1 Multi-Language Support

**Problem**: The app is hardcoded for JP→EN translation. The system prompt, honorific rules, and glossary matching all assume Japanese source text.

**Proposal**:
- Make the system prompt template language-aware (parameterise source/target language).
- Move Japanese-specific rules (honorific handling, quote conversion, onomatopoeia) into a language config module.
- Add language-specific glossary matching (e.g. Chinese uses different character ranges).
- Start with CN→EN and KR→EN as next targets.

**Benefit**: Opens the app to a much larger user base (Chinese/Korean web novel readers).

**Effort**: Medium-Large (prompt refactoring, language configs, regex adjustments).

---

### 2.2 Translation Profile Management

**Problem**: Power users translate multiple books with different AI providers, models, temperature settings, and glossary files. Switching between configurations is tedious.

**Proposal**:
- Save named **translation profiles**: (provider, model, temperature, source language, target language, glossary file, custom prompt additions).
- Quick-switch profiles from the settings screen.
- Persist profiles in the database.
- Associate each book with the profile used for it.

**Benefit**: Eliminates repetitive re-configuration between books.

**Effort**: Medium (new DB table, settings UI, profile selector dropdown).

---

### 2.3 Run History & Analytics Dashboard

**Problem**: After a translation completes, the stats (tokens used, time, batches completed) appear briefly and then are lost. There's no history.

**Proposal**:
- Persist each translation run as a record: book, timestamp, provider/model, token counts (sent/received), batch count, duration, cost estimate, completion status.
- Add a **Run History** screen showing past runs in a table.
- Add charts: cost per chapter, tokens per batch, translation speed over time.
- Allow re-running a previous configuration with one click.

**Benefit**: Users track spending and performance trends; useful for comparing providers/models.

**Effort**: Medium (new DB table, history screen, chart integration).

---

### 2.4 Glossary Review Inbox

**Problem**: AI-generated glossary entries are auto-saved during translation. Some are useful; others are noisy or incorrect. Users must manually review the glossary editor to find and clean up AI entries.

**Proposal**:
- Mark AI-generated entries as "pending review" with a flag.
- Add a **Glossary Review** panel showing only pending entries with accept/reject/edit actions.
- Batch accept/reject controls for efficiency.
- Show usage frequency (how many batches used this term).
- Show source context where the term was first encountered.

**Benefit**: Cleaner glossary over time; less noise in future translation prompts.

**Effort**: Medium (new DB column `review_status`, review UI, usage tracking).

---

### 2.5 Custom System Prompt Additions

**Problem**: The system prompt is hardcoded in `constants.dart`. Different books may need different translation instructions (e.g. "This book uses first-person narration", "Keep formal speech patterns", specific stylistic preferences).

**Proposal**:
- Add a **Custom Instructions** text area in settings (per-book or global).
- Append user instructions to the system prompt before the glossary section.
- Store in the book's DB record.

**Benefit**: Power users can fine-tune translation quality per book.

**Effort**: Small (settings UI field, string concatenation in prompt builder).

---

### 2.6 Parallel Batch Translation

**Problem**: Batches are translated sequentially. For providers with high rate limits (or local models), this wastes potential throughput.

**Proposal**:
- Add a **concurrency setting** (1–5 parallel batches, default 1).
- Use a semaphore-controlled queue that translates N batches concurrently.
- Handle cancellation/pause across all in-flight requests.
- Show progress for each active batch.

**Benefit**: 2–5× speedup for users with fast providers.

**Effort**: Medium (concurrency control, cancel token management, progress tracking for multiple active batches).

---

## Tier 3 — Lower Priority, Higher Effort

### 3.1 Web Novel Chapter Fetcher

**Problem**: Users must manually download web novels as HTML files before importing. Syosetu, Kakuyomu, and other platforms require manual copy-paste or browser extensions.

**Proposal**:
- Add URL-based import: paste a novel URL, auto-fetch chapters.
- Support Syosetu (already partially supported via HTML parser) and Kakuyomu.
- Handle pagination and chapter ordering.
- Rate-limit requests to be respectful of source sites.

**Benefit**: Eliminates the most tedious step in the workflow.

**Effort**: Large (HTML scraping, per-site parsers, rate limiting, legal/TOS considerations).

---

### 3.2 Cloud Sync & Multi-Device Support

**Problem**: Translation progress is local. Moving between machines requires copying the SQLite database.

**Proposal**:
- Optional cloud storage for translation progress (Firebase, Supabase, or simple file sync).
- Export/import database as a portable file for manual transfer.
- Conflict resolution for concurrent edits.

**Benefit**: Users can work from different machines.

**Effort**: Large (cloud integration, auth, sync logic).

---

### 3.3 Plugin/Extension System for AI Providers

**Problem**: Adding a new AI provider requires modifying the `AIService` class and rebuilding the app.

**Proposal**:
- Define an `AIProviderPlugin` interface with `fetchModels`, `generateCompletion`, `generateCompletionStream`.
- Providers are registered via plugins that can be loaded from config.
- Custom endpoint URLs and header configurations per plugin.

**Benefit**: Users can add providers (Gemini, Mistral, local Ollama) without code changes.

**Effort**: Medium-Large (plugin interface, config UI, endpoint customisation).

---

### 3.4 EPUB Reading View

**Problem**: The app produces EPUBs but can't display them. Users must use an external reader.

**Proposal**:
- Add a basic EPUB reader using `flutter_html` or a WebView.
- Allow reading the translated book directly in the app.
- Navigate chapters from the TOC.
- Search within translated text.

**Benefit**: Complete end-to-end experience in a single app.

**Effort**: Large (EPUB rendering, CSS styling, navigation, search).

---

### 3.5 Batch Splitting Controls

**Problem**: The batch builder uses a fixed character-count heuristic for splitting. Some chapters fit in one batch; others are split into parts. Users have no control over batch boundaries.

**Proposal**:
- Show actual batch boundaries in the chapter selection UI.
- Allow users to manually merge or split batches before translation.
- Add a "max tokens per batch" setting.
- Preview the system prompt + batch content token count.

**Benefit**: Users can optimise batch size for their model's context window.

**Effort**: Medium (UI for batch editing, re-batching logic).

---

## Quick Wins (< 1 day each)

| Feature | Description | Impact |
|---------|-------------|--------|
| **Dark mode toggle** | Currently follows system theme only. Add an explicit toggle in settings. | UX polish |
| **Copy translation to clipboard** | Right-click a chapter in preview to copy translated text. | Workflow speed |
| **Keyboard shortcuts** | Ctrl+Enter to start translation, Escape to cancel. | Power user efficiency |
| **Export format options** | Plain text export already exists but is not exposed in the UI. Add radio button: "EPUB / Plain Text". | Feature accessibility |
| **Chapter re-ordering** | Allow drag-and-drop chapter ordering before export. | Edge case for books with non-standard TOC ordering. |
| **Glossary search** | Add search/filter in the glossary editor dialog. | Usability for large glossaries (100+ entries). |
| **Provider-specific model filter presets** | For OpenAI, only show `gpt-*` models (already done). Extend to OpenRouter (filter by `context_length > 8k`). | Reduces model list noise. |
| **Progress notification** | Desktop notification when translation completes (useful for long runs). | UX quality of life. |
| **Auto-save glossary on close** | If the glossary has unsaved changes, auto-export to the loaded YAML path. | Prevents accidental glossary loss. |

---

## Implementation Priority Matrix

```
         High Impact
              │
   ┌──────────┼──────────┐
   │  1.1 TM  │  1.3 Preview │
   │  1.2 Cost│  1.4 Quality │
   │  1.5 Re- │              │
   │  translate│              │
Low ├──────────┼──────────────┤ High
Effort│ 2.5 Cust│  2.1 Multi-  │ Effort
   │  Prompt  │  Lang         │
   │ Quick    │  2.6 Parallel │
   │  Wins    │  3.1 Fetcher  │
   │          │  3.4 Reader   │
   └──────────┼──────────────┘
              │
         Low Impact
```

**Recommended order**: 1.2 → 1.5 → 2.5 → 1.1 → 1.4 → 1.3 → 2.2 → 2.3 → 2.4 → 2.6 → 2.1 → 3.x
