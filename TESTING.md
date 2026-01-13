# AI Novel Translator - Testing Guide

## Build Status
✅ **Build Successful** - The app has been successfully built for Linux desktop.

## Architecture Overview
The app now uses an optimized **one-call-per-chapter** architecture where each API call returns:
- **translated_html**: The translated chapter in XHTML format
- **footnotes**: A map of footnote IDs to explanations
- **summary**: A 2-3 sentence chapter summary

## Recent Refactoring
1. **TranslationEngine**: Removed chunking logic; now requests structured JSON from the AI
2. **TranslationOrchestrator**: Single API call per chapter; parses JSON response and stores in database
3. **Database Integration**: Chapter summaries are stored in the database via the `onChapterTranslated` callback
4. **Glossary System**: System honorifics (17 hardcoded entries) are marked `is_system=true` and never exported

## Key Files
- `lib/main.dart` - Single-page Flutter UI
- `lib/services/translation_orchestrator.dart` - Translation pipeline orchestration
- `lib/services/translation_engine.dart` - AI prompt building and response parsing
- `lib/services/glossary_repository.dart` - YAML import/export with database filtering
- `lib/db/app_database.dart` - Drift database schema

## Testing Steps

### 1. Run the App
```bash
flutter run -d linux
# or for web
flutter run -d chrome
```

### 2. Test Flow
1. **API Setup**
   - Select Provider (defaults to Anthropic/Claude)
   - Paste your API key
   - Select Model (defaults to claude-3-5-sonnet-20241022)

2. **File Selection**
   - Click "Select EPUB File" and choose a test EPUB
   - Optionally select a YAML glossary file (or leave empty to start fresh)

3. **Translation**
   - Click "Start Translation"
   - Watch progress bar and status updates
   - Each chapter should show progress like "Chapter 1/10 complete"

4. **Database Verification**
   - Check that chapter summaries are stored in the database
   - (SQLite database location: `~/.local/share/ai_novel_translator/` or similar)

### 3. Expected Behavior
- ✅ EPUB parses successfully
- ✅ One API call is made per chapter (not multiple calls per chapter)
- ✅ Response is parsed as JSON with `translated_html`, `footnotes`, `summary` fields
- ✅ Chapter summaries are stored in the database incrementally
- ✅ Progress bar updates after each chapter

### 4. Known Limitations
- ⏳ **Final EPUB Writing** - Translated EPUB is not yet written to disk
  - TODO: Call `buildFootnotesPage()` and inject into book structure after translation completes
  - File: `lib/services/translation_orchestrator.dart` line ~90

- ⏳ **YAML Export** - Glossary export button is not wired to UI
  - TODO: Add "Export Glossary" button that calls `glossaryRepository.exportYaml()`
  - File: `lib/main.dart` UI section

- ⏳ **Download Buttons** - No file save/download for outputs
  - TODO: Save translated EPUB and YAML to disk via file_picker

### 5. Cost Optimization
- **Before Refactoring**: 3-4 API calls per chapter (translate per chunk + summary)
- **After Refactoring**: 1 API call per chapter (all outputs in one response)
- **Result**: Significant cost and latency reduction

## Debug Checklist
If the app doesn't work as expected:
1. Check `dart analyze lib/` for any errors (should show 0 errors)
2. Verify API key is valid for selected provider/model
3. Check EPUB file is valid (try with a simple test EPUB)
4. Monitor console output for JSON parsing errors
5. Check database queries: run `sqlite3 <db_path>` to inspect stored summaries

## Next Priority Tasks
1. **EPUB Writing**: Integrate footnotes page and write translated EPUB to disk
2. **Glossary Export**: Wire "Export Glossary" button to save updated YAML
3. **Download Buttons**: Add UI buttons for saving outputs
4. **Error Handling**: Add retry logic for API failures and graceful fallbacks
5. **End-to-End Testing**: Test on real EPUB files and verify outputs

## File Locations
- **Database**: Created at runtime (Drift + SQLite)
- **Built App**: `build/linux/x64/release/bundle/ai_novel_translator`
- **Source Code**: `lib/`
- **Generated Code**: `.dart_tool/build/generated/`
