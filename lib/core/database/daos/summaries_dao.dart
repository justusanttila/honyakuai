import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/books_table.dart';
import '../tables/chapters_table.dart';
import '../tables/paragraphs_table.dart';

part 'summaries_dao.g.dart';

/// A line of a chapter's summary, on the paragraph it is about.
class SummaryLine {
  const SummaryLine({
    required this.rowId,
    required this.chapterIndex,
    required this.number,
    required this.text,
    this.outdated = false,
  });

  /// The paragraph row it is stored on.
  final int rowId;
  final int chapterIndex;

  /// The paragraph's number in the chapter, from 1; for a line joined to
  /// the paragraph above, that paragraph's.
  final int number;
  final String text;

  /// Whether the translation near it was changed by hand since.
  final bool outdated;

  /// The paragraph as people and tools name it: `c12.3`.
  String get alias => 'c${chapterIndex + 1}.$number';
}

/// What happens in the books' chapters, line by line.
@DriftAccessor(tables: [SummaryLines, Paragraphs, Chapters, Books])
class SummariesDao extends DatabaseAccessor<AppDatabase>
    with _$SummariesDaoMixin {
  SummariesDao(super.db);

  Selectable<SummaryLine> _lines(String where, List<Variable> variables) =>
      customSelect(
        '''
        SELECT s.paragraph_id, s.body, s.outdated, c.chapter_index,
               COALESCE((SELECT MAX(q.position) FROM paragraphs q
                 WHERE q.chapter_id = p.chapter_id AND q.joined = 0
                 AND q.position <= p.position), p.position) AS position
        FROM summary_lines s JOIN paragraphs p ON p.id = s.paragraph_id
        JOIN chapters c ON c.id = p.chapter_id WHERE $where
        ORDER BY c.chapter_index, p.position, s.id
        ''',
        variables: variables,
        readsFrom: {summaryLines, paragraphs, chapters},
      ).map(
        (row) => SummaryLine(
          rowId: row.read<int>('paragraph_id'),
          chapterIndex: row.read<int>('chapter_index'),
          number: row.read<int>('position') + 1,
          text: row.read<String>('body'),
          outdated: row.read<bool>('outdated'),
        ),
      );

  /// The summaries of [bookId], in the order of the book.
  Future<List<SummaryLine>> linesOf(String bookId) =>
      _lines('c.book_id = ?', [Variable.withString(bookId)]).get();

  Future<List<SummaryLine>> linesOfChapter(int chapterId) =>
      _lines('c.id = ?', [Variable.withInt(chapterId)]).get();

  Stream<List<SummaryLine>> watchChapter(int chapterId) =>
      _lines('c.id = ?', [Variable.withInt(chapterId)]).watch();

  /// Whether chapter `c` has a summary it can keep. Build 28 could save the
  /// whole list on one paragraph, its lines still marked "- 12": such a
  /// chapter counts as without one, so it is made again.
  static const _hasSummary = '''
    (SELECT COUNT(*) > 0 AND SUM(s.body LIKE '%' || char(10) || '- %') = 0
       FROM summary_lines s JOIN paragraphs q ON q.id = s.paragraph_id
       WHERE q.chapter_id = c.id)''';

  /// How many translated chapters [bookId] has, how many of them have a
  /// summary, and the characters of translation in those that have none.
  /// Chapters with no text but pictures don't count.
  Stream<({int translated, int summarized, int characters})> watchCounts(
    String bookId,
  ) =>
      customSelect(
            '''
        SELECT COUNT(*) AS translated, COALESCE(SUM(summarized), 0) AS summarized,
          COALESCE(SUM(CASE WHEN summarized THEN 0 ELSE length END), 0)
            AS characters
        FROM (
          SELECT $_hasSummary AS summarized,
                 SUM(length(p.translation)) AS length
          FROM chapters c JOIN paragraphs p ON p.chapter_id = c.id
          WHERE c.book_id = ? GROUP BY c.id
          HAVING SUM(p.joined = 0 AND p.translation = '') = 0
             AND SUM(p.translation <> '' AND p.source NOT LIKE '%{{IMG:%') > 0
        )
        ''',
            variables: [Variable.withString(bookId)],
            readsFrom: {summaryLines, paragraphs, chapters},
          )
          .map(
            (row) => (
              translated: row.read<int>('translated'),
              summarized: row.read<int>('summarized'),
              characters: row.read<int>('characters'),
            ),
          )
          .watchSingle();

  /// The translated chapters of [bookId] without a summary, in order.
  Future<List<int>> chaptersWithout(String bookId) => customSelect(
    '''
    SELECT c.id FROM chapters c JOIN paragraphs p ON p.chapter_id = c.id
    WHERE c.book_id = ? AND NOT $_hasSummary
    GROUP BY c.id
    HAVING SUM(p.joined = 0 AND p.translation = '') = 0
       AND SUM(p.translation <> '' AND p.source NOT LIKE '%{{IMG:%') > 0
    ORDER BY c.chapter_index
    ''',
    variables: [Variable.withString(bookId)],
    readsFrom: {summaryLines, paragraphs, chapters},
  ).map((row) => row.read<int>('id')).get();

  /// Makes [lines], by paragraph row, the summary of the paragraphs in
  /// [rows]: others they had go.
  Future<void> replace(Iterable<int> rows, Map<int, String> lines) =>
      transaction(() async {
        final gone = [
          for (final id in rows)
            if (!lines.containsKey(id)) id,
        ];
        for (var i = 0; i < gone.length; i += 500) {
          await (delete(summaryLines)..where(
                (s) => s.paragraphId.isIn(gone.skip(i).take(500).toList()),
              ))
              .go();
        }
        for (final MapEntry(:key, :value) in lines.entries) {
          await setLine(key, value);
        }
      });

  /// Sets the line on paragraph row [rowId]; null or an empty one takes it
  /// away.
  Future<void> setLine(int rowId, String? text, {bool outdated = false}) =>
      transaction(() async {
        final line = text?.trim() ?? '';
        final here = summaryLines.paragraphId.equals(rowId);
        if (line.isEmpty) {
          await (delete(summaryLines)..where((_) => here)).go();
          return;
        }
        // A line that is there is changed, not made again, so it stays the
        // same row for sync.
        final changed = await (update(summaryLines)..where((_) => here)).write(
          SummaryLinesCompanion(body: Value(line), outdated: Value(outdated)),
        );
        if (changed > 0) return;
        await into(summaryLines).insert(
          SummaryLinesCompanion.insert(
            paragraphId: rowId,
            body: line,
            outdated: Value(outdated),
          ),
        );
      });

  /// Puts [to] in place of the name [from] in the summaries of a series.
  Future<void> rename(int projectId, String from, String to) async {
    final old = from.trim();
    final name = to.trim();
    // A name of a letter or two is found in too much else.
    if (old == name || old.length < 3 || name.isEmpty) return;
    final whole = RegExp(
      '(?<![\\p{L}\\p{N}])${RegExp.escape(old)}(?![\\p{L}\\p{N}])',
      unicode: true,
    );
    final rows = await customSelect(
      'SELECT s.id, s.body FROM summary_lines s '
      'JOIN paragraphs p ON p.id = s.paragraph_id '
      'JOIN chapters c ON c.id = p.chapter_id '
      'JOIN books b ON b.id = c.book_id '
      'WHERE b.project_id = ? AND instr(s.body, ?) > 0',
      variables: [Variable.withInt(projectId), Variable.withString(old)],
      readsFrom: {summaryLines, paragraphs, chapters, books},
    ).get();
    for (final row in rows) {
      final before = row.read<String>('body');
      final after = before.replaceAllMapped(whole, (_) => name);
      if (after == before) continue;
      await (update(summaryLines)
            ..where((s) => s.id.equals(row.read<int>('id'))))
          .write(SummaryLinesCompanion(body: Value(after)));
    }
  }
}
