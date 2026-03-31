# Long File Split Plan

Date: 2026-03-30

## Progress

- Completed: Step 1 split for `chapter_selection_widget.dart`.
- Completed: All P0 splits (`chapter_selection_widget.dart`, `translation_engine.dart`, `translation_state_provider.dart`).
- Completed: All P1 splits (`ai_service.dart`, `app_database.dart`, `translation_orchestrator.dart`).
- Completed: All P2 splits (`translation_repository.dart`, `xhtml_builder.dart`, `epub_batch_builder.dart`, `settings_screen.dart`).
- Main file reduced from 1088 lines to 326 lines.
- `translation_engine.dart` reduced to 290 lines with logic extracted to:
	- `lib/features/translation/domain/services/translation_engine_markdown_part.dart` (457 lines)
	- `lib/features/translation/domain/services/translation_engine_metadata_part.dart` (130 lines)
- `translation_state_provider.dart` reduced to 72 lines with logic extracted to:
	- `lib/features/translation/presentation/providers/translation_state_notifier.dart` (723 lines)
	- `lib/features/translation/presentation/providers/translation_state_helpers.dart`
- Extracted:
	- `lib/features/translation/presentation/widgets/chapter_selection/chapter_selection_display_utils.dart` (107 lines)
	- `lib/features/translation/presentation/widgets/chapter_selection/chapter_selection_reset_dialogs.dart` (205 lines)
	- `lib/features/translation/presentation/widgets/chapter_selection/chapter_selection_header.dart`
	- `lib/features/translation/presentation/widgets/chapter_selection/selection_actions_bar.dart`
	- `lib/features/translation/presentation/widgets/chapter_selection/chapter_list_view.dart`
	- `lib/features/translation/presentation/widgets/chapter_selection/chapter_row_tile.dart`
	- `lib/features/translation/presentation/widgets/chapter_selection/batch_status_badge.dart`
	- `lib/features/translation/presentation/widgets/chapter_selection/chapter_selection_loader.dart`
- Validation: `flutter analyze` passes with no issues.

### P1 completion metrics

- `ai_service.dart` reduced from 595 lines to 40 lines with logic extracted to:
	- `lib/features/ai/domain/services/ai_service_completion.dart` (377 lines)
	- `lib/features/ai/domain/services/ai_service_model_fetch.dart` (152 lines)
	- `lib/features/ai/domain/services/ai_service_tool_call.dart` (74 lines)
- `app_database.dart` reduced from 538 lines to 66 lines with logic extracted to:
	- `lib/core/database/app_database_migrations.dart` (286 lines)
	- `lib/core/database/app_database_seed.dart` (70 lines)
	- `lib/core/database/app_database_maintenance.dart` (75 lines)
- `translation_orchestrator.dart` reduced from 470 lines to 127 lines with logic extracted to:
	- `lib/features/translation/domain/services/translation_orchestrator_batch_setup_part.dart` (76 lines)
	- `lib/features/translation/domain/services/translation_orchestrator_metadata_part.dart` (50 lines)
	- `lib/features/translation/domain/services/translation_orchestrator_batch_execution_part.dart` (157 lines)
	- `lib/features/translation/domain/services/translation_orchestrator_costing_part.dart` (24 lines)

### P2 completion metrics

- `translation_repository.dart` reduced from 448 lines to 244 lines with logic extracted to:
	- `lib/features/translation/data/repositories/translation_repository_write_part.dart` (184 lines)
	- `lib/features/translation/data/repositories/translation_repository_query_part.dart` (219 lines)
	- `lib/features/translation/data/repositories/translation_repository_reset_part.dart` (77 lines)
- `xhtml_builder.dart` reduced from 428 lines to 86 lines with logic extracted to:
	- `lib/features/epub/domain/services/xhtml_builder_documents_part.dart` (151 lines)
	- `lib/features/epub/domain/services/xhtml_builder_helpers_part.dart` (242 lines)
- `epub_batch_builder.dart` reduced from 421 lines to 39 lines with logic extracted to:
	- `lib/features/epub/domain/services/epub_batch_builder_metadata_part.dart` (100 lines)
	- `lib/features/epub/domain/services/epub_batch_builder_split_part.dart` (183 lines)
	- `lib/features/epub/domain/services/epub_batch_builder_batching_part.dart` (107 lines)
- `settings_screen.dart` reduced from 394 lines to 117 lines with logic extracted to:
	- `lib/features/settings/presentation/screens/settings_screen_ai_section.dart` (171 lines)
	- `lib/features/settings/presentation/screens/settings_screen_translation_section.dart` (102 lines)
	- `lib/features/settings/presentation/screens/settings_screen_data_section.dart` (76 lines)

## Scope and threshold

This plan targets maintainability splits for files over ~350 lines after removing unused HTML/array translation code.

## Current top long files (post-cleanup)

1. `lib/features/translation/presentation/widgets/chapter_selection_widget.dart` (1088)
2. `lib/features/translation/domain/services/translation_engine.dart` (876)
3. `lib/features/translation/presentation/providers/translation_state_provider.dart` (815)
4. `lib/features/ai/domain/services/ai_service.dart` (595)
5. `lib/core/database/app_database.dart` (538)
6. `lib/features/translation/domain/services/translation_orchestrator.dart` (470)
7. `lib/features/translation/data/repositories/translation_repository.dart` (448)
8. `lib/features/epub/domain/services/xhtml_builder.dart` (428)
9. `lib/features/epub/domain/services/epub_batch_builder.dart` (421)
10. `lib/features/settings/presentation/screens/settings_screen.dart` (394)
11. `lib/features/translation/domain/usecases/export_translation_usecase.dart` (377)
12. `lib/features/translation/domain/services/markdown_converter.dart` (358)

## Split priorities

## P0 (highest impact)

### 1) `chapter_selection_widget.dart` (1088) - done

Target structure:
- `chapter_selection_widget.dart` (container + composition only)
- `chapter_selection_header.dart`
- `chapter_filter_controls.dart`
- `chapter_list_view.dart`
- `chapter_row_tile.dart`
- `batch_status_badge.dart`
- `selection_actions_bar.dart`

Rules:
- Keep state mutations in provider/notifier layer.
- Extract pure presentational widgets first to avoid behavior regressions.

### 2) `translation_engine.dart` (876) - done

Target structure:
- `translation_engine.dart` (public facade only)
- `translation_prompt_builder.dart` (markdown + metadata prompt composition)
- `translation_response_parser.dart` (markdown JSON extraction/repair helpers)
- `translation_text_normalizer.dart` (quote normalization + span detection)
- `translation_token_counter.dart` (token counting/cache)

Rules:
- Keep public API signatures stable.
- Move private static helpers into dedicated internal classes/files in one pass, then simplify facade.

### 3) `translation_state_provider.dart` (815) - done

Target structure:
- `translation_state_provider.dart` (provider wiring only)
- `translation_state_notifier.dart` (state transitions)
- `translation_retry_policy.dart` (retry/backoff and attempt tracking)
- `translation_progress_actions.dart` (progress updates + batch bookkeeping)
- `translation_batch_reconstruction.dart` (DB batch reconstruction helpers)

Rules:
- Separate pure helpers from `StateNotifier` mutation methods.
- Keep cancellation token lifecycle in exactly one class.

## P1 (medium)

### 4) `ai_service.dart` (595) - done

Target structure:
- `ai_service.dart` (interface + dispatch)
- `ai_service_completion.dart` (non-stream completion)
- `ai_service_streaming.dart` (stream handling)
- `ai_service_model_fetch.dart` (model list APIs)
- `ai_service_tool_call.dart` (tool-call helper, if still needed)

### 5) `app_database.dart` (538) - done

Target structure:
- `app_database.dart` (database class + constructor)
- `app_database_migrations.dart`
- `app_database_seed.dart`
- `app_database_maintenance.dart`

### 6) `translation_orchestrator.dart` (470) - done

Target structure:
- `translation_orchestrator.dart` (flow coordination only)
- `translation_orchestrator_batch_setup.dart`
- `translation_orchestrator_metadata.dart`
- `translation_orchestrator_batch_execution.dart`
- `translation_orchestrator_costing.dart`

## P2 (nice-to-have)

### 7) `translation_repository.dart` (448) - done

Split by aggregate:
- books/metadata operations
- chapters operations
- batches operations
- export/reset operations

### 8) `xhtml_builder.dart` and `epub_batch_builder.dart` (~420 each) - done

Split by concern:
- parsing/normalization helpers
- batch sizing/splitting logic
- XHTML assembly/output helpers

### 9) `settings_screen.dart` (394) - done

Split into sections:
- provider/model section
- API key section
- translation options section
- import/export settings section

## Execution strategy

1. Start with UI splits (`chapter_selection_widget.dart`, `settings_screen.dart`) because behavior can be snapshot-tested and verified visually.
2. Split `translation_engine.dart` next, but keep one facade to minimize call-site churn.
3. Split `translation_state_provider.dart` and `translation_orchestrator.dart` after engine extraction so helper boundaries are clearer.
4. Finish with `ai_service.dart` and repository/database internal organization.

## Validation per split

- `flutter analyze` clean
- existing unit tests pass for touched areas
- no public API changes unless explicitly planned
- no behavior change in markdown translation flow
