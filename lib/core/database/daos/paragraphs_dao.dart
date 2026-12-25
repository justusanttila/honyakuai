import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../../../features/paragraphs/domain/chapter_text.dart';
import '../app_database.dart';
import '../tables/chapters_table.dart';
import '../tables/paragraphs_table.dart';

part 'paragraphs_dao.g.dart';

/// How much of a chapter is translated, without its text.
class ChapterCounts {
  const ChapterCounts({
    required this.chapterId,
    required this.bookId,
    required this.chapterIndex,
    required this.title,
    required this.translatedTitle,
    required this.lines,
    required this.paragraphs,
    required this.translated,
    required this.sourceLength,
    required this.untranslatedLength,
    this.suggestedTitle,
    this.paragraphCount,
    this.errors = 0,
    this.warnings = 0,
  });

  final int chapterId;
  final String bookId;
  final int chapterIndex;
  final String title;
  final String translatedTitle;

  /// A better title the model has for it, until the user settles it.
  final String? suggestedTitle;

  /// The rows here, and those of them that are paragraphs of their own
  /// (not joined to the one above).
  final int lines;
  final int paragraphs;
  final int translated;

  /// Characters of the original, in all and in what is not translated yet.
  final int sourceLength;
  final int untranslatedLength;

  /// The lines the original has, when known; more than [lines] when some
  /// are not on this device.
  final int? paragraphCount;

  /// Visible notes by severity.
  final int errors;
  final int warnings;

  /// The title to show: translated where there is one.
  String get shownTitle =>
      translatedTitle.trim().isEmpty ? title : translatedTitle.trim();

  bool get hasText => translated > 0;
  int get untranslated => paragraphs - translated;

  /// Whether some of the chapter's original has to be downloaded again.
  bool get lacksSource =>
      paragraphCount == null ? lines == 0 : lines < paragraphCount!;

  /// Whether all of it is translated. An empty page has nothing to
  /// translate.
  bool get isTranslated =>
      translated == paragraphs &&
      !lacksSource &&
      (paragraphs > 0 || paragraphCount == 0);
  bool get isPartlyTranslated => translated > 0 && !isTranslated;
}

/// A chapter as the reader lists it, without its text: its titles, whether
/// it has text and pictures and any of them translated, its first heading
/// when it has no title, how many paragraphs are flagged while reading, and
/// whether none of its lines are here though it has some.
typedef ChapterListing = ({
  int id,
  int chapterIndex,
  String title,
  String translatedTitle,
  String? suggestedTitle,
  String? sourceUrl,
  bool hasText,
  bool hasTranslation,
  bool hasPicture,
  bool hasDonePicture,
  String? heading,
  int flags,
  bool lacksLines,
});

/// One line of the original as a run's planner sees it.
class PlanLine {
  const PlanLine({
    required this.chapterId,
    required this.chapterIndex,
    required this.id,
    required this.length,
    this.gapBefore = false,
    this.joined = false,
    this.translated = false,
    this.isPicture = false,
  });

  final int chapterId;
  final int chapterIndex;
  final int id;

  /// Characters of the original.
  final int length;
  final bool gapBefore;
  final bool joined;
  final bool translated;
  final bool isPicture;
}

/// Reads and writes the book's text, paragraph by paragraph.
@DriftAccessor(tables: [Chapters, Paragraphs, ParagraphNotes, TranslationEdits])
class ParagraphsDao extends DatabaseAccessor<AppDatabase>
    with _$ParagraphsDaoMixin {
  ParagraphsDao(super.db);

  /// Adds the lines of a chapter that are not here yet, by their place,
  /// and notes how many it has. Lines already here stay as they are.
  Future<void> insertLines(
    int chapterId,
    List<({String text, bool gapBefore})> lines,
  ) => transaction(() async {
    final here = {for (final row in await rowsOf(chapterId)) row.position};
    await batch((b) {
      b.insertAll(paragraphs, [
        for (final (i, line) in lines.indexed)
          if (!here.contains(i))
            ParagraphsCompanion.insert(
              chapterId: chapterId,
              position: i,
              gapBefore: Value(line.gapBefore),
              source: line.text,
            ),
      ]);
    });
    await (update(chapters)..where((c) => c.id.equals(chapterId))).write(
      ChaptersCompanion(paragraphCount: Value(lines.length)),
    );
  });

  /// Moves rows to other places in their chapter, by id. The rest keep
  /// theirs, so the new places have to be free or left by these.
  Future<void> renumber(Map<int, int> places) => batch((b) {
    for (final MapEntry(key: id, value: place) in places.entries) {
      b.update(
        paragraphs,
        ParagraphsCompanion(position: Value(place)),
        where: (p) => p.id.equals(id),
      );
    }
  });

  /// Sets which rows come after a break between scenes, by id.
  Future<void> saveGaps(Iterable<int> ids) => batch((b) {
    for (final id in ids) {
      b.update(
        paragraphs,
        const ParagraphsCompanion(gapBefore: Value(true)),
        where: (p) => p.id.equals(id),
      );
    }
  });

  Future<List<ParagraphRow>> rowsOf(int chapterId) =>
      (select(paragraphs)
            ..where((p) => p.chapterId.equals(chapterId))
            ..orderBy([(p) => OrderingTerm.asc(p.position)]))
          .get();

  /// The first paragraphs of the original, to tell its language from.
  Future<List<String>> firstSources(String bookId, {int limit = 400}) =>
      customSelect(
        'SELECT p.source FROM paragraphs p JOIN chapters c '
        'ON c.id = p.chapter_id WHERE c.book_id = ? '
        'ORDER BY c.chapter_index, p.position LIMIT ?',
        variables: [Variable.withString(bookId), Variable.withInt(limit)],
        readsFrom: {chapters, paragraphs},
      ).map((row) => row.read<String>('source')).get();

  /// The rows of every chapter of the book, by chapter id, in order. That
  /// is the whole text of the book: only for work that needs all of it.
  Future<Map<int, List<ParagraphRow>>> rowsOfBook(String bookId) => _rowsWhere(
    (p) => p.chapterId.isInQuery(
      selectOnly(chapters)
        ..addColumns([chapters.id])
        ..where(chapters.bookId.equals(bookId)),
    ),
  );

  /// The rows of the chapters [chapterIds], by chapter id, in order.
  Future<Map<int, List<ParagraphRow>>> rowsOfChapters(
    Iterable<int> chapterIds,
  ) => _rowsWhere((p) => p.chapterId.isIn(chapterIds));

  Future<Map<int, List<ParagraphRow>>> _rowsWhere(
    Expression<bool> Function($ParagraphsTable) where,
  ) async {
    final rows =
        await (select(paragraphs)
              ..where(where)
              ..orderBy([
                (p) => OrderingTerm.asc(p.chapterId),
                (p) => OrderingTerm.asc(p.position),
              ]))
            .get();
    final result = <int, List<ParagraphRow>>{};
    for (final row in rows) {
      (result[row.chapterId] ??= []).add(row);
    }
    return result;
  }

  /// Those of the rows [ids] whose text is translated, joined lines
  /// included.
  Future<Set<int>> withTranslation(Set<int> ids) async {
    final result = <int>{};
    final all = ids.toList();
    for (var i = 0; i < all.length; i += 500) {
      final part = all.skip(i).take(500).join(', ');
      for (final row in await customSelect(
        'SELECT id FROM paragraphs WHERE id IN ($part) '
        "AND (translation <> '' OR joined = 1)",
        readsFrom: {paragraphs},
      ).get()) {
        result.add(row.read<int>('id'));
      }
    }
    return result;
  }

  /// The lines of the book's chapters without their text, to plan a run
  /// with: a novel of a thousand chapters is read in a moment.
  Future<List<PlanLine>> planLines(String bookId) =>
      customSelect(
        '''
    SELECT c.id AS chapter_id, c.chapter_index, p.id, p.gap_before, p.joined,
           length(p.source) AS length, p.translation <> '' AS translated,
           CASE WHEN instr(p.source, '{{IMG:') > 0 THEN p.source END AS picture
    FROM chapters c JOIN paragraphs p ON p.chapter_id = c.id
    WHERE c.book_id = ?
    ORDER BY c.chapter_index, p.position
    ''',
        variables: [Variable.withString(bookId)],
        readsFrom: {chapters, paragraphs},
      ).map((row) {
        final picture = row.readNullable<String>('picture');
        return PlanLine(
          chapterId: row.read<int>('chapter_id'),
          chapterIndex: row.read<int>('chapter_index'),
          id: row.read<int>('id'),
          length: row.read<int>('length'),
          gapBefore: row.read<bool>('gap_before'),
          joined: row.read<bool>('joined'),
          translated: row.read<bool>('translated'),
          isPicture: picture != null && ChapterParagraph.isPictureLine(picture),
        );
      }).get();

  Future<List<ParagraphNoteRow>> notesOf(int chapterId) =>
      _notes('p.chapter_id = ?', [Variable.withInt(chapterId)]);

  /// The notes of the whole book with where each one is, in order.
  Future<List<({int chapterIndex, int position, ParagraphNoteRow note})>>
  placedNotesOf(String bookId) =>
      customSelect(
            '''
    SELECT n.*, c.chapter_index AS at_chapter, p.position AS at_position
    FROM paragraph_notes n JOIN paragraphs p ON p.id = n.paragraph_id
    JOIN chapters c ON c.id = p.chapter_id WHERE c.book_id = ?
    ORDER BY c.chapter_index, p.position, n.id
    ''',
            variables: [Variable.withString(bookId)],
            readsFrom: {paragraphNotes, paragraphs, chapters},
          )
          .map(
            (row) => (
              chapterIndex: row.read<int>('at_chapter'),
              position: row.read<int>('at_position'),
              note: paragraphNotes.map(row.data),
            ),
          )
          .get();

  /// Fires at once and again whenever any chapter's text or notes change.
  Stream<void> watchText() => customSelect(
    'SELECT 1',
    readsFrom: {chapters, paragraphs, paragraphNotes},
  ).watch();

  Future<List<ParagraphNoteRow>> _notes(
    String where,
    List<Variable> variables,
  ) => customSelect(
    'SELECT n.* FROM paragraph_notes n JOIN paragraphs p '
    'ON p.id = n.paragraph_id WHERE $where '
    'ORDER BY p.chapter_id, p.position, n.id',
    variables: variables,
    readsFrom: {paragraphNotes, paragraphs, chapters},
  ).map((row) => paragraphNotes.map(row.data)).get();

  /// Sets the translation of rows, by id; an empty one is not translated.
  Future<void> saveTranslations(Map<int, String> translations) async {
    if (translations.isEmpty) return;
    await batch((b) {
      for (final MapEntry(key: id, value: text) in translations.entries) {
        b.update(
          paragraphs,
          ParagraphsCompanion(translation: Value(text)),
          where: (p) => p.id.equals(id),
        );
      }
    });
  }

  /// Sets whether rows go on with the paragraph above, by id.
  Future<void> saveJoined(Map<int, bool> joined) async {
    if (joined.isEmpty) return;
    await batch((b) {
      for (final MapEntry(key: id, value: on) in joined.entries) {
        b.update(
          paragraphs,
          ParagraphsCompanion(joined: Value(on)),
          where: (p) => p.id.equals(id),
        );
      }
    });
  }

  /// Makes the notes of the rows named in [wanted] exactly those given.
  /// Notes that stay the same are not written again, so nothing about them
  /// has to sync.
  Future<void> replaceNotes(
    Map<int, List<ParagraphNotesCompanion>> wanted,
  ) async {
    if (wanted.isEmpty) return;
    final ids = wanted.keys.toList();
    final stored = <int, List<ParagraphNoteRow>>{};
    for (var i = 0; i < ids.length; i += 500) {
      for (final note
          in await (select(paragraphNotes)..where(
                (n) => n.paragraphId.isIn(ids.skip(i).take(500).toList()),
              ))
              .get()) {
        (stored[note.paragraphId] ??= []).add(note);
      }
    }
    final gone = <int>[];
    final added = <ParagraphNotesCompanion>[];
    for (final MapEntry(key: id, value: notes) in wanted.entries) {
      final left = [...?stored[id]];
      for (final note in notes) {
        final at = left.indexWhere(
          (row) =>
              row.code == note.code.value &&
              row.severity == note.severity.value &&
              row.origin == note.origin.value &&
              row.message == note.message.value &&
              row.quote == note.quote.value &&
              row.suggestion == note.suggestion.value,
        );
        if (at >= 0) {
          left.removeAt(at);
        } else {
          added.add(note.copyWith(paragraphId: Value(id)));
        }
      }
      gone.addAll(left.map((row) => row.id));
    }
    if (gone.isEmpty && added.isEmpty) return;
    await batch((b) {
      b.deleteWhere(paragraphNotes, (n) => n.id.isIn(gone));
      b.insertAll(paragraphNotes, added);
    });
  }

  /// Takes the translation off chapters, with its notes and summary. Lines joined by
  /// hand or by the model stay joined.
  Future<void> clearTranslations(Iterable<int> chapterIds) =>
      transaction(() async {
        for (final id in chapterIds) {
          await customUpdate(
            'DELETE FROM paragraph_notes WHERE paragraph_id IN '
            '(SELECT id FROM paragraphs WHERE chapter_id = ?)',
            variables: [Variable.withInt(id)],
            updates: {paragraphNotes},
            updateKind: UpdateKind.delete,
          );
          await customUpdate(
            'DELETE FROM summary_lines WHERE paragraph_id IN '
            '(SELECT id FROM paragraphs WHERE chapter_id = ?)',
            variables: [Variable.withInt(id)],
            updates: {attachedDatabase.summaryLines},
            updateKind: UpdateKind.delete,
          );
          await (update(paragraphs)..where(
                (p) => p.chapterId.equals(id) & p.translation.equals('').not(),
              ))
              .write(const ParagraphsCompanion(translation: Value('')));
        }
      });

  /// Deletes the book's text, notes, bookmarks and summaries.
  Future<void> deleteByBook(String bookId) => transaction(() async {
    const ofBook = 'SELECT id FROM chapters WHERE book_id = ?';
    await customUpdate(
      'DELETE FROM paragraph_notes WHERE paragraph_id IN '
      '(SELECT id FROM paragraphs WHERE chapter_id IN ($ofBook))',
      variables: [Variable.withString(bookId)],
      updates: {paragraphNotes},
      updateKind: UpdateKind.delete,
    );
    await customUpdate(
      'DELETE FROM bookmarks WHERE paragraph_id IN '
      '(SELECT id FROM paragraphs WHERE chapter_id IN ($ofBook))',
      variables: [Variable.withString(bookId)],
      updates: {attachedDatabase.bookmarks},
      updateKind: UpdateKind.delete,
    );
    await customUpdate(
      'DELETE FROM summary_lines WHERE paragraph_id IN '
      '(SELECT id FROM paragraphs WHERE chapter_id IN ($ofBook))',
      variables: [Variable.withString(bookId)],
      updates: {attachedDatabase.summaryLines},
      updateKind: UpdateKind.delete,
    );
    await customUpdate(
      'DELETE FROM paragraphs WHERE chapter_id IN ($ofBook)',
      variables: [Variable.withString(bookId)],
      updates: {paragraphs},
      updateKind: UpdateKind.delete,
    );
    await (delete(
      translationEdits,
    )..where((e) => e.bookId.equals(bookId))).go();
  });

  /// Deletes the text whose chapters are gone: what sync left here of a
  /// book it took off the device, as those lines never synced.
  Future<void> deleteOrphans() => transaction(() async {
    await customUpdate(
      'DELETE FROM paragraphs WHERE chapter_id NOT IN '
      '(SELECT id FROM chapters)',
      updates: {paragraphs},
      updateKind: UpdateKind.delete,
    );
    await customUpdate(
      'DELETE FROM paragraph_notes WHERE paragraph_id NOT IN '
      '(SELECT id FROM paragraphs)',
      updates: {paragraphNotes},
      updateKind: UpdateKind.delete,
    );
    await customUpdate(
      'DELETE FROM bookmarks WHERE paragraph_id NOT IN '
      '(SELECT id FROM paragraphs)',
      updates: {attachedDatabase.bookmarks},
      updateKind: UpdateKind.delete,
    );
    await customUpdate(
      'DELETE FROM summary_lines WHERE paragraph_id NOT IN '
      '(SELECT id FROM paragraphs)',
      updates: {attachedDatabase.summaryLines},
      updateKind: UpdateKind.delete,
    );
  });

  static const _countsOf = '''
    SELECT c.id, c.book_id, c.chapter_index, c.title, c.translated_title,
           c.suggested_title, c.paragraph_count,
           COUNT(p.id) AS row_count,
           COALESCE(SUM(p.joined = 0), 0) AS paragraph_rows,
           COALESCE(SUM(p.joined = 0 AND p.translation <> ''), 0) AS translated,
           COALESCE(SUM(length(p.source)), 0) AS source_length,
           COALESCE(SUM(CASE WHEN p.joined = 0 AND p.translation = ''
             THEN length(p.source) ELSE 0 END), 0) AS untranslated_length,
           COALESCE(n.errors, 0) AS errors,
           COALESCE(n.warnings, 0) AS warnings
    FROM chapters c
    LEFT JOIN paragraphs p ON p.chapter_id = c.id
    LEFT JOIN (
      SELECT q.chapter_id AS chapter_id, SUM(m.severity = 'error') AS errors,
             SUM(m.severity = 'warning') AS warnings
      FROM paragraph_notes m JOIN paragraphs q ON q.id = m.paragraph_id
      GROUP BY q.chapter_id
    ) n ON n.chapter_id = c.id
  ''';

  Selectable<ChapterCounts> _counts(String bookId, {int? chapterIndex}) =>
      customSelect(
        '$_countsOf WHERE c.book_id = ? '
        '${chapterIndex == null ? '' : 'AND c.chapter_index = ? '}'
        'GROUP BY c.id ORDER BY c.chapter_index',
        variables: [
          Variable.withString(bookId),
          if (chapterIndex != null) Variable.withInt(chapterIndex),
        ],
        readsFrom: {chapters, paragraphs, paragraphNotes},
      ).map(
        (row) => ChapterCounts(
          chapterId: row.read<int>('id'),
          bookId: row.read<String>('book_id'),
          chapterIndex: row.read<int>('chapter_index'),
          title: row.read<String>('title'),
          translatedTitle: row.read<String>('translated_title'),
          suggestedTitle: row.readNullable<String>('suggested_title'),
          paragraphCount: row.readNullable<int>('paragraph_count'),
          lines: row.read<int>('row_count'),
          paragraphs: row.read<int>('paragraph_rows'),
          translated: row.read<int>('translated'),
          sourceLength: row.read<int>('source_length'),
          untranslatedLength: row.read<int>('untranslated_length'),
          errors: row.read<int>('errors'),
          warnings: row.read<int>('warnings'),
        ),
      );

  /// The book's chapters in order with how much of each is translated.
  Future<List<ChapterCounts>> countsOf(String bookId) => _counts(bookId).get();

  Stream<List<ChapterCounts>> watchCounts(String bookId) =>
      _watchBook(() => countsOf(bookId), (chapters) => chapters.length);

  /// What [read] finds in some chapters, again whenever their text or
  /// notes, or the tables [also], change. A look at every paragraph of a novel of thousands of
  /// chapters takes a good part of a second, and chapters may be coming in
  /// one after another: there it rests a moment between two looks, so that
  /// the pages being read get their turn.
  Stream<T> _watchBook<T>(
    Future<T> Function() read,
    int Function(T found) chaptersOf, {
    Set<ResultSetImplementation> also = const {},
  }) async* {
    final changes = customSelect(
      'SELECT 1',
      readsFrom: {chapters, paragraphs, paragraphNotes, ...also},
    ).watch();
    await for (final _ in changes) {
      final found = await read();
      yield found;
      final chapters = chaptersOf(found);
      if (chapters > 500) {
        await Future<void>.delayed(Duration(microseconds: 300 * chapters));
      }
    }
  }

  /// How much of the chapter at [chapterIndex] is translated, or null when
  /// there is none.
  Future<ChapterCounts?> countsAt(String bookId, int chapterIndex) =>
      _counts(bookId, chapterIndex: chapterIndex).getSingleOrNull();

  /// SQL: line `p` is only a picture.
  static const _isPicture =
      "(instr(p.source, '{{IMG:') > 0 "
      "AND trim(p.source, '{}IMG:0123456789 \u3000' || char(9)) = '')";

  /// What the reader lists of each chapter of the book, in order, again when
  /// that changes: not each time some text does. No text is read, but for the
  /// first heading of a chapter without a title.
  Stream<List<ChapterListing>> watchListing(String bookId) => _watchBook(
    () => _listing(bookId).get(),
    (chapters) => chapters.length,
  ).distinct(listEquals);

  Selectable<ChapterListing> _listing(String bookId) =>
      customSelect(
        '''
        SELECT c.id, c.chapter_index, c.title, c.translated_title,
          c.suggested_title, c.source_url,
          EXISTS(SELECT 1 FROM paragraphs p WHERE p.chapter_id = c.id
            AND NOT $_isPicture) AS has_text,
          EXISTS(SELECT 1 FROM paragraphs p WHERE p.chapter_id = c.id
            AND p.translation <> '' AND NOT $_isPicture) AS has_translation,
          c.image_refs <> '[]' AND EXISTS(SELECT 1 FROM paragraphs p
            WHERE p.chapter_id = c.id AND $_isPicture) AS has_picture,
          c.image_refs <> '[]' AND EXISTS(SELECT 1 FROM paragraphs p
            WHERE p.chapter_id = c.id AND p.translation <> ''
            AND $_isPicture) AS has_done_picture,
          CASE WHEN trim(c.title) = '' THEN
            (SELECT p.source FROM paragraphs p WHERE p.chapter_id = c.id
              AND p.source LIKE '#%' ORDER BY p.position LIMIT 1)
          END AS heading,
          COALESCE(f.flags, 0) AS flags,
          $_lacksLines AS lacks_lines
        FROM chapters c
        LEFT JOIN (
          SELECT p.chapter_id, COUNT(DISTINCT p.id) AS flags
          FROM paragraph_notes n JOIN paragraphs p ON p.id = n.paragraph_id
          WHERE n.code = 'reader_flag' GROUP BY p.chapter_id
        ) f ON f.chapter_id = c.id
        WHERE c.book_id = ? ORDER BY c.chapter_index
        ''',
        variables: [Variable.withString(bookId)],
        readsFrom: {chapters, paragraphs, paragraphNotes},
      ).map(
        (row) => (
          id: row.read<int>('id'),
          chapterIndex: row.read<int>('chapter_index'),
          title: row.read<String>('title'),
          translatedTitle: row.read<String>('translated_title'),
          suggestedTitle: row.readNullable<String>('suggested_title'),
          sourceUrl: row.readNullable<String>('source_url'),
          hasText: row.read<bool>('has_text'),
          hasTranslation: row.read<bool>('has_translation'),
          hasPicture: row.read<bool>('has_picture'),
          hasDonePicture: row.read<bool>('has_done_picture'),
          heading: row.readNullable<String>('heading'),
          flags: row.read<int>('flags'),
          lacksLines: row.read<bool>('lacks_lines'),
        ),
      );

  /// The indices of the book's fully translated chapters.
  Stream<Set<int>> watchTranslatedChapterIndices(String bookId) =>
      customSelect(
        '''
        SELECT c.chapter_index FROM chapters c
        WHERE c.book_id = ? AND $_wholeChapter
        ''',
        variables: [Variable.withString(bookId)],
        readsFrom: {chapters, paragraphs},
      ).watch().map(
        (rows) => {for (final row in rows) row.read<int>('chapter_index')},
      );

  /// SQL: chapter `c` has text, all of it here and all of it translated.
  static const _wholeChapter = '''
    (c.paragraph_count = 0
      OR EXISTS (SELECT 1 FROM paragraphs p WHERE p.chapter_id = c.id))
    AND NOT EXISTS (
      SELECT 1 FROM paragraphs p
      WHERE p.chapter_id = c.id AND p.joined = 0 AND p.translation = ''
    )
    AND COALESCE(c.paragraph_count, 0) <=
      (SELECT COUNT(*) FROM paragraphs p WHERE p.chapter_id = c.id)
  ''';

  /// Per book: the chapters stored, how many of them are translated, and
  /// how many of those that can be read (the translated ones, or all of a
  /// book read as is) come before the reader's place.
  /// Books with no chapters stored yet are left out.
  Stream<Map<String, ({int stored, int translated, int read})>>
  watchChapterCounts() => _watchBook(
    () async {
      final rows = await customSelect(
        '''
        SELECT c.book_id AS book_id, COUNT(*) AS stored,
          SUM(CASE WHEN $_wholeChapter THEN 1 ELSE 0 END) AS translated,
          SUM(CASE WHEN c.chapter_index < COALESCE(b.chapters_read, 0)
            AND (b.read_as_is = 1 OR ($_wholeChapter))
            THEN 1 ELSE 0 END) AS read_through
        FROM chapters c JOIN books b ON b.id = c.book_id
        GROUP BY c.book_id
        ''',
        readsFrom: {books, chapters, paragraphs},
      ).get();
      return {
        for (final row in rows)
          row.read<String>('book_id'): (
            stored: row.read<int>('stored'),
            translated: row.read<int>('translated'),
            read: row.read<int>('read_through'),
          ),
      };
    },
    (books) => books.values.fold(0, (sum, book) => sum + book.stored),
    also: {books},
  );

  /// Whether any of the book's text is translated.
  Stream<bool> watchHasTranslation(String bookId) => customSelect(
    '''
    SELECT EXISTS(
      SELECT 1 FROM paragraphs p JOIN chapters c ON c.id = p.chapter_id
      WHERE c.book_id = ? AND p.translation <> ''
    ) AS has
    ''',
    variables: [Variable.withString(bookId)],
    readsFrom: {chapters, paragraphs},
  ).watchSingle().map((row) => row.read<bool>('has')).distinct();

  /// SQL: chapter `c` has lines, but none of them are here.
  static const _lacksLines = '''
    (COALESCE(c.paragraph_count, 1) > 0 AND NOT EXISTS
      (SELECT 1 FROM paragraphs p WHERE p.chapter_id = c.id))''';

  /// How many of the chapters listed of a book that is downloading have come,
  /// and whether the one at [chapterIndex] has, or without one any.
  Future<({int here, int listed, bool ready})> arrivedOf(
    String bookId, {
    int? chapterIndex,
  }) async {
    final row = await customSelect(
      '''
      SELECT COUNT(*) AS listed,
        COALESCE(SUM(NOT $_lacksLines), 0) AS here,
        COALESCE(MAX(NOT $_lacksLines
          AND (?2 IS NULL OR c.chapter_index = ?2)), 0) AS ready
      FROM chapters c WHERE c.book_id = ?1
      ''',
      variables: [Variable.withString(bookId), Variable(chapterIndex)],
    ).getSingle();
    return (
      here: row.read<int>('here'),
      listed: row.read<int>('listed'),
      ready: row.read<bool>('ready'),
    );
  }

  /// Whether the book has any chapters stored.
  Future<bool> bookHasChapters(String bookId) async {
    final row = await customSelect(
      'SELECT EXISTS(SELECT 1 FROM chapters WHERE book_id = ?) AS has',
      variables: [Variable.withString(bookId)],
      readsFrom: {chapters},
    ).getSingle();
    return row.read<bool>('has');
  }

  /// The most edits kept for undo in a book.
  static const editsKept = 40;

  Future<int> addEdit({
    required String bookId,
    required String description,
    required String changes,
    String? turnId,
  }) => transaction(() async {
    final id = await into(translationEdits).insert(
      TranslationEditsCompanion.insert(
        bookId: bookId,
        description: description,
        changes: changes,
        turnId: Value(turnId),
        at: DateTime.now(),
      ),
    );
    await customUpdate(
      'DELETE FROM translation_edits WHERE book_id = ?1 AND id NOT IN '
      '(SELECT id FROM translation_edits WHERE book_id = ?1 '
      'ORDER BY id DESC LIMIT $editsKept)',
      variables: [Variable.withString(bookId)],
      updates: {translationEdits},
      updateKind: UpdateKind.delete,
    );
    return id;
  });

  /// The edits that can be undone, oldest first.
  Stream<List<TranslationEditRow>> watchEdits(String bookId) =>
      _edits(bookId).watch();
  Future<List<TranslationEditRow>> editsOf(String bookId) =>
      _edits(bookId).get();

  Selectable<TranslationEditRow> _edits(String bookId) =>
      select(translationEdits)
        ..where((e) => e.bookId.equals(bookId))
        ..orderBy([(e) => OrderingTerm.asc(e.id)]);

  Future<void> deleteEdit(int id) =>
      (delete(translationEdits)..where((e) => e.id.equals(id))).go();
}
