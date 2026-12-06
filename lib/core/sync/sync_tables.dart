import 'package:drift_row_sync/drift_row_sync.dart';

/// The log of what belongs to no one book: the series and their
/// glossaries.
const libraryScope = 'library';

/// HonyakuAI's synced tables for `drift_row_sync`, owners before what they
/// own.
///
/// Each book is a log of its own, named by its id (which names the book on
/// every device: `syosetu-n9669bk`, `file-<hash>`), so a device syncs the
/// books it wants and a long novel's log never mixes with another's. A
/// book's chapters, batches, the chapters' places in batches and its
/// pictures go in its log, one row each, so editing one passage sends that
/// batch's changed fields and nothing else. The series and the glossary
/// share the library's log, with the shelves and the series on them;
/// moving a book to another series is a change to the book's `project_id`.
///
/// Left on the device:
/// - where a book's file is (`epub_path`, `yaml_path`), and whether its
///   pictures' bytes are here (`images_stored_at`): the bytes travel
///   apart from the rows, by their hash;
/// - `batches.is_exported`, about this device's export;
/// - the model conversations (`ai_sessions`): the translator's can be as
///   long as the book and only matters to a run in progress.
///
/// A row that has a natural key gets its uid from it (`uidFrom`): a
/// chapter is `<book id>/chapter/<index>` on every device, a glossary term
/// `<series uid>/term/<term>`. The same book imported on two devices before
/// they synced then comes together as one book rather than clashing on
/// `UNIQUE (book_id, chapter_index)`, and a book deleted and imported again
/// comes back on every device.
///
/// `LibrarySync` (features/account) runs the rounds; the tests sync two
/// databases through an in-memory log to keep the registry honest.
List<SyncedTable> honyakuSyncTables() => const [
  SyncedTable(
    'projects',
    columns: ['name', 'created_at'],
    scope: RowScope.fixed(libraryScope),
  ),
  SyncedTable(
    'glossary_entries',
    columns: [
      'term',
      'preferred_en',
      'notes',
      'priority',
      'aliases',
      'last_seen_chapter',
      'is_system',
      'updated_at',
      'project_id',
    ],
    scope: RowScope.fixed(libraryScope),
    references: {'project_id': 'projects'},
    uidFrom:
        "CASE WHEN {row}.is_system = 1 THEN 'honorific-' || {row}.term "
        'ELSE (SELECT uid FROM projects WHERE id = {row}.project_id) '
        "|| '/term/' || {row}.term END",
  ),
  // Shelves and what is on them belong to the library, like the series:
  // every device sees every shelf, whichever books it holds, so a shelf
  // can be the unit a device chooses to keep ("sync this shelf").
  SyncedTable(
    'shelves',
    columns: ['name', 'position', 'created_at'],
    scope: RowScope.fixed(libraryScope),
    uidFrom: "'shelf/' || lower({row}.name)",
  ),
  SyncedTable(
    'shelf_series',
    columns: ['shelf_id', 'project_id', 'added_at'],
    scope: RowScope.fixed(libraryScope),
    references: {'shelf_id': 'shelves', 'project_id': 'projects'},
    uidFrom:
        '(SELECT uid FROM shelves WHERE id = {row}.shelf_id) '
        "|| '/series/' || (SELECT uid FROM projects WHERE id = {row}.project_id)",
  ),
  SyncedTable(
    'books',
    uid: 'id',
    columns: [
      'title',
      'author',
      'language',
      'translated_title',
      'translated_author',
      'created_at',
      // When it was opened last, on any device: the library's Continue
      // reading follows the reader across devices.
      'last_accessed_at',
      'project_id',
      'input_style',
      'synopsis',
      'tags',
      'translated_synopsis',
      'translated_tags',
      'total_chapters',
      'story_status',
      'cover_url',
      // A path in the book's pictures, which sync with it.
      'cover_picture',
      'details_updated_at',
      'story_started_at',
      'latest_chapter_at',
      // Read in its own language, not translated.
      'read_as_is',
    ],
    scope: RowScope.own(),
    references: {'project_id': 'projects'},
  ),
  SyncedTable(
    'chapters',
    columns: [
      'book_id',
      'chapter_index',
      'title',
      'translated_title',
      'html_prefix',
      'html_suffix',
      'source_href',
      'original_filename',
      'image_refs',
      'translated_html',
    ],
    scope: RowScope.via('book_id'),
    references: {'book_id': 'books'},
    uidFrom: "{row}.book_id || '/chapter/' || {row}.chapter_index",
  ),
  SyncedTable(
    'batches',
    columns: [
      'book_id',
      'batch_index',
      'batch_type',
      'original_text',
      'translated_text',
      'is_translated',
      'translated_at',
      'summary',
      'chapter_titles',
      'source_markdown',
      'translated_markdown',
      'review_status',
      'issues',
      'revision',
    ],
    scope: RowScope.via('book_id'),
    references: {'book_id': 'books'},
    uidFrom: "{row}.book_id || '/batch/' || {row}.batch_index",
  ),
  SyncedTable(
    'chapter_batch_junction',
    columns: ['chapter_id', 'batch_id', 'sequence_order', 'part_number'],
    scope: RowScope.via('batch_id'),
    references: {'chapter_id': 'chapters', 'batch_id': 'batches'},
    uidFrom:
        '(SELECT uid FROM chapters WHERE id = {row}.chapter_id) '
        "|| '/in/' || (SELECT uid FROM batches WHERE id = {row}.batch_id) "
        "|| '/' || COALESCE({row}.part_number, 0)",
  ),
  SyncedTable(
    'book_images',
    columns: ['book_id', 'path', 'sha256', 'media_type', 'byte_size'],
    scope: RowScope.via('book_id'),
    references: {'book_id': 'books'},
    uidFrom: "{row}.book_id || '/picture/' || {row}.path",
  ),
];
