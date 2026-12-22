import 'dart:isolate';

import '../../../core/database/app_database.dart';
import '../../paragraphs/domain/source_lines.dart';
import '../../translation/data/models/translatable_chapter.dart';
import '../../translation/data/repositories/translation_repository.dart';
import 'web_novel_source_refill.dart';

/// Puts the breaks between scenes back into web novels imported before
/// they were kept.
///
/// The import used to treat any run of blank lines as one paragraph
/// boundary, so a break the author made with two or more blank lines was
/// lost. The file such an import left still has them: the stored lines that
/// follow a break there are marked.
abstract final class SceneGapBackfill {
  /// The lines of each of [parsed] with a break, by the chapter's index.
  static Map<int, List<SourceLine>> _withBreaks(
    List<TranslatableChapter> parsed,
  ) {
    final result = <int, List<SourceLine>>{};
    for (final (i, chapter) in parsed.indexed) {
      final lines = sourceLinesOf(chapter.htmlContent);
      if (!lines.any((line) => line.gapBefore)) continue;
      result[TranslationRepository.chapterIndexOf(chapter.id) ?? i] = lines;
    }
    return result;
  }

  /// [_withBreaks] off the UI thread, on its own so the isolate gets the
  /// chapters and nothing else.
  static Future<Map<int, List<SourceLine>>> _readBreaks(
    List<TranslatableChapter> parsed,
  ) => Isolate.run(() => _withBreaks(parsed));

  /// Marks the breaks in book [bookId] from its chapters as [parsed] from
  /// its file. Returns how many chapters changed.
  static Future<int> run(
    AppDatabase db,
    String bookId,
    List<TranslatableChapter> parsed,
  ) async {
    final chapters = await _readBreaks(parsed);
    if (chapters.isEmpty) return 0;

    var changed = 0;
    await db.transaction(() async {
      for (final chapter in await db.chaptersDao.getChaptersByBook(bookId)) {
        final lines = chapters[chapter.chapterIndex];
        if (lines == null) continue;
        final rows = await db.paragraphsDao.rowsOf(chapter.id);
        final places = WebNovelSourceRefill.placesIn(
          [for (final row in rows) row.source],
          [for (final line in lines) line.text],
          at: [for (final row in rows) row.position],
        );
        if (places == null) continue;
        final after = [
          for (final (i, row) in rows.indexed)
            if (!row.gapBefore && lines[places[i]].gapBefore) row.id,
        ];
        if (after.isEmpty) continue;
        await db.paragraphsDao.saveGaps(after);
        changed++;
      }
    });
    return changed;
  }
}
