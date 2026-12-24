import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/text/furigana.dart';
import '../../translation/domain/services/paragraph_joins.dart';
import '../domain/chapter_text.dart';

/// A paragraph some words were found in, and whether in its translation
/// (else in its original).
typedef FoundParagraph = ({
  int chapterId,
  int chapterIndex,
  int number,
  bool inTranslation,
});

/// Builds the patterns for SQLite's LIKE that let through every text a
/// search in Dart could find something in, and little else.
abstract final class LikePattern {
  static bool _foldsBeyondAscii(String char) =>
      char.codeUnitAt(0) > 127 && char.toLowerCase() != char.toUpperCase();

  /// SQLite ignores the case of ASCII letters only, so one of another
  /// alphabet stands for any character.
  static String _char(String char) =>
      _foldsBeyondAscii(char) || '%_\\'.contains(char) ? '_' : char;

  /// Texts with [words] in them.
  static String containing(String words) =>
      '%${words.runes.map((r) => _char(String.fromCharCode(r))).join()}%';

  /// Whether a match of [containing] still has to be looked at.
  static bool isLoose(String words) =>
      words.runes.any((r) => _char(String.fromCharCode(r)) == '_');

  /// Texts with the characters of [words] in that order, whatever comes
  /// between them, such as the readings in `{野|の}{中|なか}`.
  static String scattered(String words) =>
      '%${words.runes.map((r) => _char(String.fromCharCode(r))).join('%')}%';
}

/// Looks for words in a book without reading its text into memory.
extension ParagraphSearch on AppDatabase {
  /// The paragraphs of [bookId] with [words] in the translation or the
  /// original (without its readings), in the order of the book. Case makes no
  /// difference. [chapterIndex] limits it to a chapter.
  Future<List<FoundParagraph>> findParagraphs(
    String bookId,
    String words, {
    bool inTranslation = true,
    bool inSource = true,
    int? chapterIndex,
  }) async {
    final query = words.toLowerCase();
    if (query.isEmpty) return const [];
    // Most rows are settled by the database. The text comes along only where
    // a reading, a line joined to the one above or a letter beyond ASCII
    // leaves it open.
    final rows = await customSelect(
      '''
      WITH found AS (
        SELECT p.id, p.chapter_id, c.chapter_index, p.position, p.joined,
          p.source, p.translation,
          ?2 AND p.translation LIKE ?4 AS translated,
          ?3 AND instr(p.source, '{') = 0 AND p.source LIKE ?4 AS plain,
          ?3 AND instr(p.source, '{') > 0 AND p.source LIKE ?5 AS annotated,
          CASE WHEN ?3 AND p.joined THEN
            (SELECT q.source FROM paragraphs q
              WHERE q.chapter_id = p.chapter_id
              AND q.position = p.position - 1)
          END AS before
        FROM paragraphs p JOIN chapters c ON c.id = p.chapter_id
        WHERE c.book_id = ?1 ${chapterIndex == null ? '' : 'AND c.chapter_index = ?7'}
      )
      SELECT chapter_id, chapter_index, translated, plain,
        CASE WHEN joined THEN COALESCE((
          SELECT MAX(q.position) FROM paragraphs q
          WHERE q.chapter_id = found.chapter_id AND q.joined = 0
          AND q.position <= found.position), position)
        ELSE position END AS head,
        CASE WHEN translated AND ?6 THEN translation END AS check_translation,
        CASE WHEN annotated OR before IS NOT NULL OR (plain AND ?6)
          THEN source END AS check_source,
        before
      FROM found
      WHERE translated OR plain OR annotated
        OR (before IS NOT NULL AND before || source LIKE ?5)
      ORDER BY chapter_index, position
      ''',
      variables: [
        Variable.withString(bookId),
        Variable.withBool(inTranslation),
        Variable.withBool(inSource),
        Variable.withString(LikePattern.containing(query)),
        Variable.withString(LikePattern.scattered(query)),
        Variable.withBool(LikePattern.isLoose(query)),
        if (chapterIndex != null) Variable.withInt(chapterIndex),
      ],
      readsFrom: {chapters, paragraphs},
    ).get();
    bool holds(String text) =>
        Furigana.strip(text).toLowerCase().contains(query);
    final result = <FoundParagraph>[];
    for (final row in rows) {
      final translation = row.readNullable<String>('check_translation');
      final source = row.readNullable<String>('check_source');
      final before = row.readNullable<String>('before');
      final translated =
          row.read<bool>('translated') &&
          (translation == null || translation.toLowerCase().contains(query));
      final original = source == null
          ? row.read<bool>('plain')
          : holds(source) ||
                (before != null &&
                    holds(ParagraphJoins.joinSource(before, source)));
      if (!translated && !original) continue;
      final found = (
        chapterId: row.read<int>('chapter_id'),
        chapterIndex: row.read<int>('chapter_index'),
        number: row.read<int>('head') + 1,
        inTranslation: translated,
      );
      final last = result.lastOrNull;
      // A line joined to one that was found is the same paragraph.
      if (last != null &&
          last.chapterId == found.chapterId &&
          last.number == found.number) {
        continue;
      }
      result.add(found);
    }
    return result;
  }

  /// The paragraphs of the chapters [chapterIds] that may show words the
  /// pattern [like] lets through, as the reader shows them: in the
  /// translation, or in the original where there is none or the book is read
  /// as is ([original]). [like] is null to have them all.
  Future<Map<int, List<ChapterParagraph>>> shownParagraphs(
    List<int> chapterIds, {
    required ({String close, String scattered})? like,
    required bool original,
  }) async {
    // The marks of the Markdown don't show, and may stand inside a word.
    String bare(String column) =>
        "replace(replace(replace($column, '*', ''), '==', ''), '^', '')";
    final rows = await customSelect(
      '''
      SELECT p.id, p.chapter_id, c.chapter_index, p.position, p.joined,
        p.source, CASE WHEN ?1 THEN '' ELSE p.translation END AS translation
      FROM paragraphs p JOIN chapters c ON c.id = p.chapter_id
      WHERE p.chapter_id IN (${chapterIds.join(', ')})
      ${like == null ? '' : '''
      AND CASE WHEN NOT ?1 AND p.translation <> '' THEN
          ${bare('p.translation')} LIKE ?2 OR p.translation LIKE '%](%'
        ELSE ${bare('p.source')} LIKE ?2 OR p.source LIKE '%](%'
          OR (instr(p.source, '{') > 0 AND p.source LIKE ?3)
          OR p.joined OR EXISTS(SELECT 1 FROM paragraphs q
            WHERE q.chapter_id = p.chapter_id
            AND q.position = p.position + 1 AND q.joined)
        END'''}
      ORDER BY c.chapter_index, p.position
      ''',
      variables: [
        Variable.withBool(original),
        if (like != null) ...[
          Variable.withString(like.close),
          Variable.withString(like.scattered),
        ],
      ],
      readsFrom: {chapters, paragraphs},
    ).get();
    final result = <int, List<ChapterParagraph>>{};
    for (final row in rows) {
      final id = row.read<int>('chapter_id');
      final line = SourceRow(
        id: row.read<int>('id'),
        position: row.read<int>('position'),
        source: row.read<String>('source'),
      );
      final its = result[id] ??= [];
      if (row.read<bool>('joined')) {
        // One whose paragraph was left out goes with it.
        final above = its.lastOrNull;
        if (above == null || above.lastNumber != line.position) continue;
        its.last = ChapterParagraph(
          chapterIndex: above.chapterIndex,
          rows: [...above.rows, line],
          translation: above.translation,
        );
        continue;
      }
      final translation = row.read<String>('translation');
      its.add(
        ChapterParagraph(
          chapterIndex: row.read<int>('chapter_index'),
          rows: [line],
          translation: translation.isEmpty ? null : translation,
        ),
      );
    }
    return result;
  }
}
