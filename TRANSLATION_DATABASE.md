# Translation Database Implementation

## Overview
Implemented a complete translation storage and EPUB export system that stores translated chapter content in the database and exports fully translated EPUBs.

## Database Changes

### New Table: TranslatedChapters
```dart
class TranslatedChapters extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get chapterId => text()();
  IntColumn get chapterIndex => integer()(); // 0-based chapter index
  TextColumn get originalTitle => text()();
  TextColumn get translatedHtml => text()(); // The translated XHTML content
  TextColumn get footnotes => text().withDefault(const Constant('{}'))(); // JSON map
  DateTimeColumn get translatedAt => dateTime().withDefault(currentDateAndTime)();
}
```

### Schema Version
- Updated from version 2 to version 3
- Added migration logic to create the new table on upgrade

### New Database Methods
```dart
// Store/update translated chapter
Future<void> upsertTranslatedChapter(TranslatedChaptersCompanion chapter)

// Get all translated chapters (ordered by index)
Future<List<TranslatedChapter>> getAllTranslatedChapters()

// Get specific translated chapter by ID
Future<TranslatedChapter?> getTranslatedChapter(String chapterId)

// Clear all translated chapters (used when starting new translation)
Future<void> clearTranslatedChapters()
```

## Translation Flow Changes

### Updated Callback Signature
Changed from:
```dart
onChapterTranslated(String chapterId, String title, String summaryText)
```

To:
```dart
onChapterTranslated(
  String chapterId,
  int chapterIndex,
  String title,
  String translatedHtml,
  String summaryText,
  Map<int, String> footnotes
)
```

### Translation Storage
When each chapter is translated, the system now stores:
1. **Chapter Summary** (in ChapterSummaries table) - unchanged
2. **Translated Content** (in TranslatedChapters table) - NEW
   - Full translated HTML/XHTML
   - Chapter index for proper ordering
   - Original title
   - Footnotes as JSON

### Auto-Clear on New Translation
When starting a new translation, the system automatically clears old translated chapters to prevent mixing translations from different books.

## EPUB Export Changes

### Previous Behavior
- Only exported original EPUB with updated title/author metadata
- Translated content was not included
- Message: "EPUB exported (metadata only)"

### New Behavior
1. Retrieves all translated chapters from database
2. Replaces original chapter content with translated HTML
3. Updates book metadata (title, author)
4. Writes complete translated EPUB
5. Supports partial chapter translation (only exports what was translated)

### Export Process
```dart
// 1. Get translated chapters from database
final translatedChapters = await _db.getAllTranslatedChapters();

// 2. Replace content in EPUB chapters
for (final translatedChapter in translatedChapters) {
  if (translatedChapter.chapterIndex < epubChapters.length) {
    epubChapters[translatedChapter.chapterIndex].HtmlContent = 
      translatedChapter.translatedHtml;
  }
}

// 3. Write EPUB with translated content
final epubData = await EpubWriter.writeBook(originalBook);
```

## Features

### ✅ Full Translation Storage
- Every translated chapter is stored in the database
- Includes HTML content, footnotes, and metadata

### ✅ Partial Chapter Support
- Works correctly when translating only selected chapters
- Exports only the chapters that were translated
- Filename includes chapter range (e.g., `book_ch1-5_translated.epub`)

### ✅ Persistent Storage
- Translations survive app restarts
- Can export EPUB even after closing and reopening the app
- Database migration ensures compatibility

### ✅ Clean State Management
- Automatically clears old translations when starting new book
- Prevents mixing content from different books

## File Structure

```
lib/
├── db/
│   ├── app_database.dart          # Database schema with TranslatedChapters
│   └── app_database.g.dart        # Generated Drift code
├── services/
│   └── translation_orchestrator.dart  # Updated callback signature
└── main.dart                       # Storage and export logic
```

## Usage

### Translation
1. Select EPUB file
2. Configure API and model
3. Optionally select chapter range
4. Click "Start Translation"
5. Translated content is automatically stored in database

### Export
1. After translation completes, click "Export EPUB"
2. Choose save location
3. EPUB file includes all translated chapters
4. Status shows: "EPUB exported with N translated chapter(s)"

## Testing

To verify the implementation works:

1. **Translate a book** (or selected chapters)
2. **Close the app** (optional - to test persistence)
3. **Reopen and load the same EPUB**
4. **Click Export EPUB**
5. **Verify** the exported EPUB contains translated content

## Benefits

1. **Complete Feature**: Translation actually exports translated books
2. **Reliable**: Content stored in persistent SQLite database
3. **Flexible**: Works with full or partial chapter translation
4. **Efficient**: No need to re-translate for export
5. **Safe**: Clear separation between different book translations
