# Code Restructuring Implementation

This document outlines the comprehensive code restructuring that has been implemented following a feature-first architecture with Riverpod + Hooks for state management and Drift for type-safe SQL persistence.

## What Has Been Completed

### Phase 1: Project Setup & Dependencies ✅
- ✅ Updated `pubspec.yaml` with Drift, Riverpod, Hooks, and FlutterSecureStorage
- ✅ Removed Hive dependencies
- ✅ Added freezed for immutable state classes

### Phase 2: Database Layer (Drift Migration) ✅
- ✅ Created Drift table definitions:
  - `glossary_table.dart` - Glossary entries with system honorifics support
  - `chapter_summary_table.dart` - Chapter summaries and metadata
  - `book_metadata_table.dart` - Book-level metadata
  - `translated_chapter_table.dart` - Translated chapter storage
- ✅ Created DAOs (Data Access Objects):
  - `glossary_dao.dart` - Glossary CRUD operations with reactive streams
  - `chapter_dao.dart` - Chapter and translation data access
  - `metadata_dao.dart` - Book metadata operations
- ✅ Created `app_database.dart` with schema versioning and system honorific seeding

### Phase 3: State Management (Riverpod + Hooks) ✅
- ✅ Core Providers:
  - `database_provider.dart` - Drift database and DAO providers
  - `settings_provider.dart` - Settings with auto-save and secure storage for API keys
  - `ai_service_provider.dart` - AI service configuration
- ✅ Feature Providers:
  - `translation_state_provider.dart` - Translation state management with freezed states
  - `glossary_provider.dart` - Glossary management with reactive streams

### Phase 4: Models & Constants ✅
- ✅ Moved models to feature folders:
  - `features/glossary/data/models/glossary.dart`
  - `features/translation/data/models/translation_batch.dart`
  - `features/translation/data/models/translation_session.dart`
- ✅ Moved constants:
  - `core/constants/honorifics.dart`

### Phase 5: Services ✅
- ✅ Refactored and moved services:
  - `features/settings/domain/services/settings_service.dart` - Updated to use FlutterSecureStorage
  - `features/ai/domain/services/ai_service.dart` - AI provider abstraction
  - `features/translation/domain/services/cost_estimator.dart` - Cost estimation
  - `features/glossary/domain/services/glossary_yaml.dart` - YAML import/export
  - `features/glossary/data/repositories/glossary_repository.dart` - Drift-based glossary repository

### Phase 6: UI Components ✅
- ✅ Created minimal main entry point (`main_new.dart`)
- ✅ Created translation screen with HookConsumerWidget
- ✅ Created widgets:
  - `file_input_section.dart` - EPUB and YAML file pickers
  - `chapter_selection_widget.dart` - Chapter selection UI
  - `cost_estimate_widget.dart` - Cost estimation display
  - `progress_indicator_widget.dart` - Translation progress tracking
  - `action_buttons_widget.dart` - Start/Pause/Cancel/Export actions
  - `glossary_editor_dialog.dart` - Glossary CRUD UI

## What Still Needs Implementation

### Large Service Files (Requires Manual Refactoring)
Due to their size and complexity, these files need careful manual refactoring:

1. **Translation Services** (~1500 lines total):
   - `translation_orchestrator.dart` (960 lines) - Needs splitting into:
     - Core orchestration logic
     - HTML processing helper
     - Fake translation helper
   - `translation_engine.dart` - Needs Drift integration
   - Integration with Drift database for chapter storage

2. **EPUB Services** (~1300 lines total):
   - `epub_pipeline.dart` (579 lines) - Needs splitting into:
     - `epub_parser.dart` - Chapter extraction and TOC parsing
     - `epub_batch_builder.dart` - Batch building logic
   - `epub_exporter.dart` (716 lines) - Needs splitting into:
     - `xhtml_builder.dart` - XHTML generation
     - `epub_zip_builder.dart` - ZIP building
     - Main export coordinator

3. **Glossary Services**:
   - `glossary_manager.dart` - Needs Drift integration
   - `glossary_matcher.dart` - Move to feature folder

4. **Use Cases** (Optional but Recommended):
   - `start_translation_usecase.dart`
   - `pause_translation_usecase.dart`
   - `export_translation_usecase.dart`

### Additional Components
- Translation repository implementation
- EPUB chapter parsing integration
- Actual translation workflow connection
- Test updates for new architecture

## How to Complete the Restructuring

### Step 1: Run Code Generation
```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

This will generate:
- Drift database code (*.g.dart files)
- Freezed state classes (*.freezed.dart files)

### Step 2: Update Old main.dart
The original `main.dart` (2786 lines) should be replaced with `main_new.dart` or integrated carefully.

### Step 3: Refactor Large Service Files
The large service files need to be split and refactored with Drift integration. This is a significant task that requires:
- Understanding existing business logic
- Splitting into smaller, focused files
- Updating database calls to use Drift DAOs
- Testing thoroughly

### Step 4: Update Tests
Update test files to work with the new architecture:
- Wrap tests in `ProviderScope`
- Use Drift in-memory database for testing
- Mock providers as needed

## Architecture Benefits

### Before
- **All UI** in single 2786-line file
- **Hive** for persistence (no type safety, no SQL)
- **setState** for state management (no reactivity)
- Service files > 500 lines
- No clear separation of concerns

### After
- **Feature-first** architecture with clear boundaries
- **Drift** for type-safe SQL persistence
- **Riverpod + Hooks** for reactive state management
- **Small, focused** files (< 300 lines each)
- **Clear separation**: Data / Domain / Presentation
- **Secure storage** for API keys
- **Auto-save** settings
- **Reactive UI** updates via streams

## File Structure

```
lib/
├── core/
│   ├── constants/
│   │   └── honorifics.dart
│   ├── database/
│   │   ├── app_database.dart
│   │   ├── tables/
│   │   │   ├── glossary_table.dart
│   │   │   ├── chapter_summary_table.dart
│   │   │   ├── book_metadata_table.dart
│   │   │   └── translated_chapter_table.dart
│   │   └── daos/
│   │       ├── glossary_dao.dart
│   │       ├── chapter_dao.dart
│   │       └── metadata_dao.dart
│   └── providers/
│       ├── database_provider.dart
│       ├── settings_provider.dart
│       └── ai_service_provider.dart
├── features/
│   ├── translation/
│   │   ├── data/
│   │   │   └── models/
│   │   │       ├── translation_batch.dart
│   │   │       └── translation_session.dart
│   │   ├── domain/
│   │   │   └── services/
│   │   │       └── cost_estimator.dart
│   │   └── presentation/
│   │       ├── providers/
│   │       │   ├── translation_state.dart
│   │       │   └── translation_state_provider.dart
│   │       ├── screens/
│   │       │   └── translation_screen.dart
│   │       └── widgets/
│   │           ├── file_input_section.dart
│   │           ├── chapter_selection_widget.dart
│   │           ├── cost_estimate_widget.dart
│   │           ├── progress_indicator_widget.dart
│   │           └── action_buttons_widget.dart
│   ├── glossary/
│   │   ├── data/
│   │   │   ├── models/
│   │   │   │   └── glossary.dart
│   │   │   └── repositories/
│   │   │       └── glossary_repository.dart
│   │   ├── domain/
│   │   │   └── services/
│   │   │       └── glossary_yaml.dart
│   │   └── presentation/
│   │       ├── providers/
│   │       │   └── glossary_provider.dart
│   │       └── widgets/
│   │           └── glossary_editor_dialog.dart
│   ├── ai/
│   │   └── domain/
│   │       └── services/
│   │           └── ai_service.dart
│   └── settings/
│       └── domain/
│           └── services/
│               └── settings_service.dart
└── main_new.dart
```

## Notes

- The old `lib/db/app_database.dart` used Hive and should be removed after migration
- The old `lib/models/` folder can be removed after verifying all imports are updated
- The old `lib/constants/` folder can be removed
- The old `lib/services/` folder contains large files that need refactoring before removal
- Settings now use FlutterSecureStorage for API keys (more secure than encrypted SharedPreferences)
- All state changes trigger auto-save to persistence
- UI updates are reactive via Riverpod streams
- Database queries are type-safe with Drift
