import 'package:drift_row_sync/drift_row_sync.dart';

import 'lost_series.dart';

/// The log of what belongs to no one book: the series and their
/// glossaries.
const libraryScope = 'library';

/// Which lines of a web novel wait for their translation, as SQL over the
/// paragraph named {p}: Narou and Kakuyomu have them for any device. Lines
/// joined by hand, which get no translation of their own, sync at once.
const _untranslatedNovel =
    "{p}.translation = '' AND {p}.joined = 0 "
    'AND EXISTS '
    '(SELECT 1 FROM chapters c WHERE c.id = {p}.chapter_id '
    "AND (c.book_id LIKE 'syosetu-%' OR c.book_id LIKE 'kakuyomu-%'))";

/// A column added after the library's log began: rows written before come
/// without it, and go in with it empty.
const _added = LocalWhen('0');

/// HonyakuAI's synced tables for `drift_row_sync`, owners before what they
/// own.
///
/// The library's log holds the series, their glossaries, the shelves and
/// the series on them, and every book's own row (titles, synopsis, cover,
/// reading place), so every device lists the whole library and knows where
/// it was in each book. Each book's content is a log of its own, named by
/// its id (which names the book on every device: `syosetu-n9669bk`,
/// `file-<hash>`): its chapters, its paragraphs with their translation,
/// notes, bookmarks and summary lines, and its pictures, one row each, so editing one paragraph sends
/// that paragraph and nothing else. A device only pulls the logs of the
/// books it keeps (`books.download_state` is null); the others show a cloud
/// mark and download when opened, and a log nobody writes to goes to the
/// cloud's archive.
///
/// A web novel's paragraphs stay on the device until they are translated
/// ([_untranslatedNovel]): each device downloads the original from the site
/// again (`WebNovelSourceRefill`), which keeps what the cloud holds of a
/// novel to its translation. A translated paragraph goes with its original,
/// so a translation is never without what it translates, also when the
/// author changes or removes the chapter.
///
/// Left on the device:
/// - where a book's file is (`epub_path`, `yaml_path`), and whether its
///   pictures' bytes are here (`images_stored_at`): the bytes travel
///   apart from the rows, by their hash;
/// - whether the book is downloaded here (`download_state`);
/// - what can be undone in Review (`translation_edits`);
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
/// Such a book also comes from the second device as it was imported, with
/// no translation, and later than the first device's: the tables' `blanks`
/// keep that from wiping the titles and text translated before. Each device
/// had made a series for it too; [foldLostSeries] puts the one left without
/// its book away.
///
/// `LibrarySync` (features/account) runs the rounds; the tests sync two
/// databases through an in-memory log to keep the registry honest.
List<SyncedTable> honyakuSyncTables() => [
  const SyncedTable(
    'projects',
    columns: ['name', 'created_at', 'honorifics'],
    scope: RowScope.fixed(libraryScope),
    localWhen: {'honorifics': _added},
  ),
  const SyncedTable(
    'glossary_entries',
    columns: [
      'term',
      'preferred_en',
      'notes',
      'priority',
      'aliases',
      'reading',
      'gender',
      'is_system',
      'updated_at',
      'project_id',
    ],
    scope: RowScope.fixed(libraryScope),
    references: {'project_id': 'projects'},
    localWhen: {'reading': _added, 'gender': _added},
    uidFrom:
        "CASE WHEN {row}.is_system = 1 THEN 'honorific-' || {row}.term "
        'ELSE (SELECT uid FROM projects WHERE id = {row}.project_id) '
        "|| '/term/' || {row}.term END",
  ),
  // How names are said aloud, in the same way: one for a word in a series.
  // Builds before it leave these rows alone.
  const SyncedTable(
    'word_readings',
    columns: ['word', 'symbols', 'respelling', 'updated_at', 'project_id'],
    scope: RowScope.fixed(libraryScope),
    references: {'project_id': 'projects'},
    uidFrom:
        '(SELECT uid FROM projects WHERE id = {row}.project_id) '
        "|| '/reading/' || lower({row}.word)",
  ),
  // Those for every book.
  const SyncedTable(
    'common_readings',
    columns: ['word', 'respelling', 'updated_at'],
    scope: RowScope.fixed(libraryScope),
    uidFrom: "'reading/' || lower({row}.word)",
  ),
  // Those of a voice that has words of its own, for a series or every book.
  const SyncedTable(
    'voice_readings',
    columns: [
      'voice',
      'everywhere',
      'word',
      'respelling',
      'updated_at',
      'project_id',
    ],
    scope: RowScope.fixed(libraryScope),
    references: {'project_id': 'projects'},
    uidFrom:
        "'reading/' || {row}.voice || '/' || "
        "CASE WHEN {row}.everywhere = 1 THEN '' "
        "ELSE (SELECT uid FROM projects WHERE id = {row}.project_id) || '/' "
        'END || lower({row}.word)',
  ),
  // The voices that come first in the lists.
  const SyncedTable(
    'favorite_voices',
    columns: ['voice', 'added_at'],
    scope: RowScope.fixed(libraryScope),
    uidFrom: "'voice/' || {row}.voice",
  ),
  // The voices copied from recordings, each made again on every device.
  const SyncedTable(
    'copied_voices',
    columns: ['voice', 'model', 'name', 'heard', 'added_at'],
    scope: RowScope.fixed(libraryScope),
    uidFrom: "'copied/' || {row}.voice",
  ),
  // Shelves and what is on them belong to the library, like the series:
  // every device sees every shelf, whichever books it holds, so a shelf
  // can be the unit a device chooses to keep ("sync this shelf").
  const SyncedTable(
    'shelves',
    columns: ['name', 'position', 'created_at'],
    scope: RowScope.fixed(libraryScope),
    uidFrom: "'shelf/' || lower({row}.name)",
  ),
  const SyncedTable(
    'shelf_series',
    columns: ['shelf_id', 'project_id', 'added_at'],
    scope: RowScope.fixed(libraryScope),
    references: {'shelf_id': 'shelves', 'project_id': 'projects'},
    uidFrom:
        '(SELECT uid FROM shelves WHERE id = {row}.shelf_id) '
        "|| '/series/' || (SELECT uid FROM projects WHERE id = {row}.project_id)",
  ),
  const SyncedTable(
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
      'cover_sha256',
      'reading_place',
      // A web novel's page on its site, where its Japanese is downloaded
      // from again.
      'source_url',
      // Read in its own language, not translated.
      'read_as_is',
      // Followed for new chapters, and how many the reader has seen.
      'followed_at',
      'seen_chapters',
      // How far into it the reader is.
      'chapters_read',
    ],
    scope: RowScope.fixed(libraryScope),
    references: {'project_id': 'projects'},
    localWhen: {
      'followed_at': _added,
      'seen_chapters': _added,
      'chapters_read': _added,
    },
    // A book deleted on one device stays where another translated, edited
    // or read it after the deletion, and comes back on the others.
    keptByLaterEdits: true,
    blanks: {'language': 'und'},
    onConflict: foldLostSeries,
  ),
  const SyncedTable(
    'chapters',
    columns: [
      'book_id',
      'chapter_index',
      'title',
      'translated_title',
      // Whether the user chose that title.
      'title_by_hand',
      'suggested_title',
      'html_prefix',
      'html_suffix',
      'source_href',
      'original_filename',
      'image_refs',
      // How many lines it has: a device that has fewer lacks the ones that
      // stayed on another.
      'paragraph_count',
      // The chapter's page on the site, which the Japanese is fetched
      // from again on another device.
      'source_url',
      'site_number',
    ],
    scope: RowScope.under('book_id'),
    references: {'book_id': 'books'},
    localWhen: {
      'title_by_hand': LocalWhen('0', fill: 0),
      'suggested_title': _added,
      'site_number': _added,
    },
    uidFrom: "{row}.book_id || '/chapter/' || {row}.chapter_index",
    blanks: {'title_by_hand': 0},
  ),
  SyncedTable(
    'paragraphs',
    columns: [
      'chapter_id',
      'position',
      'gap_before',
      'joined',
      'source',
      'translation',
    ],
    scope: const RowScope.via('chapter_id'),
    references: {'chapter_id': 'chapters'},
    uidFrom:
        "(SELECT c.book_id || '/' || c.chapter_index FROM chapters c "
        "WHERE c.id = {row}.chapter_id) || '/' || {row}.position",
    blanks: {'gap_before': 0, 'joined': 0},
    // A line that goes on with the one above has no translation of its own.
    blankTogether: {'joined', 'translation'},
    heldWhen: _untranslatedNovel.replaceAll('{p}', '{row}'),
  ),
  SyncedTable(
    'paragraph_notes',
    columns: [
      'paragraph_id',
      'code',
      'severity',
      'origin',
      'message',
      'quote',
      'suggestion',
    ],
    scope: const RowScope.via('paragraph_id'),
    references: {'paragraph_id': 'paragraphs'},
    // What the checks find is the same on every device: one note, not one
    // from each.
    uidFrom:
        '(SELECT uid FROM paragraphs WHERE id = {row}.paragraph_id) '
        "|| '/' || {row}.code || '/' "
        '|| substr(COALESCE({row}.quote, {row}.message), 1, 24)',
    heldWhen:
        'EXISTS (SELECT 1 FROM paragraphs p WHERE p.id = {row}.paragraph_id '
        'AND ${_untranslatedNovel.replaceAll('{p}', 'p')})',
  ),
  SyncedTable(
    'bookmarks',
    columns: ['paragraph_id', 'created_at'],
    scope: const RowScope.via('paragraph_id'),
    references: {'paragraph_id': 'paragraphs'},
    // The same line marked on two devices is one bookmark.
    uidFrom:
        '(SELECT uid FROM paragraphs WHERE id = {row}.paragraph_id) '
        "|| '/bookmark'",
    // Like the notes, a bookmark waits until its line can go.
    heldWhen:
        'EXISTS (SELECT 1 FROM paragraphs p WHERE p.id = {row}.paragraph_id '
        'AND ${_untranslatedNovel.replaceAll('{p}', 'p')})',
  ),
  SyncedTable(
    'summary_lines',
    columns: ['paragraph_id', 'body', 'outdated'],
    scope: const RowScope.via('paragraph_id'),
    references: {'paragraph_id': 'paragraphs'},
    // A paragraph has one, whichever device made it.
    uidFrom:
        '(SELECT uid FROM paragraphs WHERE id = {row}.paragraph_id) '
        "|| '/summary'",
    heldWhen:
        'EXISTS (SELECT 1 FROM paragraphs p WHERE p.id = {row}.paragraph_id '
        'AND ${_untranslatedNovel.replaceAll('{p}', 'p')})',
  ),
  const SyncedTable(
    'book_images',
    columns: ['book_id', 'path', 'sha256', 'media_type', 'byte_size'],
    scope: RowScope.under('book_id'),
    references: {'book_id': 'books'},
    uidFrom: "{row}.book_id || '/picture/' || {row}.path",
  ),
];

/// The chapter of its book the row [uid] of [table] belongs to, by its
/// index, or null for the chapters themselves and what isn't in one, which a
/// device takes before any text. A paragraph's uid begins with it, and those
/// of its notes, bookmark and summary line with the paragraph's; a row with a
/// uid of its own comes with the chapters.
int? chapterOfRow(String table, String uid) => switch (table) {
  'paragraphs' ||
  'paragraph_notes' ||
  'bookmarks' ||
  'summary_lines' => int.tryParse(uid.split('/').elementAtOrNull(1) ?? ''),
  _ => null,
};
