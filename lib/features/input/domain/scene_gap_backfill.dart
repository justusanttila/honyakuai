import 'dart:io';
import 'dart:isolate';

import '../../../core/database/app_database.dart';
import '../../paragraphs/domain/source_lines.dart';
import 'syosetu_html_parser.dart';
import 'web_novel_source_refill.dart';

/// Puts the breaks between scenes back into web novels imported before
/// they were kept.
///
/// The import used to treat any run of blank lines as one paragraph
/// boundary, so a break the author made with two or more blank lines was
/// lost. The novel's combined file still has them: it is parsed again, and
/// the stored lines that follow a break there are marked.
abstract final class SceneGapBackfill {
  /// Bump to run the backfill again on every book.
  static const version = 2;

  static String prefsKey(String bookId) => 'scene_gaps_v${version}_$bookId';

  /// The lines of each chapter with a break, by the chapter's index, from
  /// the combined file at [path]. Runs off the UI thread.
  static Future<Map<int, List<SourceLine>>> chaptersOfFile(String path) =>
      Isolate.run(() async {
        final parsed = SyosetuHtmlParser().parseContent(
          await File(path).readAsString(),
        );
        final result = <int, List<SourceLine>>{};
        for (final (i, chapter) in parsed.chapters.indexed) {
          final lines = sourceLinesOf(chapter.htmlContent);
          if (!lines.any((line) => line.gapBefore)) continue;
          final number = RegExp(r'chapter_(\d+)$').firstMatch(chapter.id);
          result[int.tryParse(number?.group(1) ?? '') ?? i] = lines;
        }
        return result;
      });

  /// Marks the breaks in book [bookId] from its combined file at [path].
  /// Returns how many chapters changed.
  static Future<int> run(AppDatabase db, String bookId, String path) async {
    if (!await File(path).exists()) return 0;
    final chapters = await chaptersOfFile(path);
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
