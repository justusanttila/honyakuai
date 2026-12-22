import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/text/furigana.dart';
import '../../../services/app_logger.dart';
import '../../paragraphs/domain/source_lines.dart';
import '../../translation/data/models/translatable_chapter.dart';
import 'syosetu/chapter_numbers.dart';
import 'syosetu/syosetu_importer.dart';

/// What [WebNovelSourceRefill.run] did.
class SourceRefillResult {
  const SourceRefillResult({required this.filled, required this.missing});

  /// Chapters that got their Japanese back.
  final int filled;

  /// Chapters still without some of it: they are no longer on the site, or
  /// the author has rewritten lines that are translated here.
  final int missing;

  static const nothing = SourceRefillResult(filled: 0, missing: 0);
}

/// Downloads a synced web novel's Japanese from its site again.
///
/// Sync leaves the Japanese of a web novel that is not translated yet on
/// the device that imported it (see `honyakuSyncTables`): the site has it,
/// and it would be most of what the cloud holds of the novel. Another
/// device gets the chapters with only their translated paragraphs, and this
/// brings the rest: each chapter that lacks lines is downloaded from its page
/// on the site, read as an import reads it, and gets them. Chapters stored
/// before they kept their page are found in the novel's contents, by their
/// place and title.
class WebNovelSourceRefill {
  WebNovelSourceRefill({required this.db, required this.importer});

  final AppDatabase db;
  final Future<SyosetuImporter> Function() importer;

  static final _running = <String, Future<SourceRefillResult>>{};

  /// Whether book [bookId] is having its Japanese downloaded now.
  static bool isRunning(String bookId) => _running.containsKey(bookId);

  /// Whether book [bookId] has chapters waiting for their Japanese.
  Future<bool> needsSource(String bookId) async {
    return (await _lacking(db, bookId)).isNotEmpty;
  }

  /// Fills book [bookId]'s chapters from its site. Runs once at a
  /// time per book; a second call waits for the first. Throws
  /// [SyosetuImportException] (or a network error) when the site can't
  /// be read.
  Future<SourceRefillResult> run(String bookId) =>
      _running[bookId] ??= _run(bookId).whenComplete(() {
        // A block: returning the removed future would wait for itself.
        _running.remove(bookId);
      });

  Future<SourceRefillResult> _run(String bookId) async {
    final book = await db.booksDao.getBook(bookId);
    if (book == null) return SourceRefillResult.nothing;
    final novel = novelOfBook(bookId, book.sourceUrl);
    if (novel == null) return SourceRefillResult.nothing;
    final wanted = await _lacking(db, bookId);
    if (wanted.isEmpty) return SourceRefillResult.nothing;

    AppLogger().i('Downloading the Japanese of $bookId from its site');
    final sites = await importer();
    var filled = 0;
    final unplaced = <_Chapter>[];
    for (final chapter in wanted) {
      final url = chapter.sourceUrl;
      final page = url == null ? null : Uri.tryParse(url);
      if (page == null || !novel.isKakuyomu && episodeNumberOf(url) == null) {
        unplaced.add(chapter);
        continue;
      }
      final episode = await sites.chapterAt(novel, page);
      if (episode == null) continue;
      final read = await SyosetuImportResult(
        novel: novel,
        title: book.title,
        author: book.author,
        episodes: [(chapter.index + 1, episode)],
        episodeCount: 1,
        missingEpisodes: const [],
        cachedEpisodes: 0,
      ).parsed();
      if (read.chapters.isEmpty) continue;
      if (await _fill(db, chapter, read.chapters.first.htmlContent)) filled++;
    }
    if (unplaced.isNotEmpty) {
      final ends = (await db.chaptersDao.endsOf(bookId))!;
      final result = await sites.importNovel(
        novel,
        firstEpisode: siteNumberOf(ends.first),
        maxNewEpisodes: ends.last.chapterIndex + 1,
      );
      final chapters = (await result.parsed()).chapters;
      filled += await _fillFrom(db, chapters, unplaced);
      await sites.clearPages(result.novel);
    }
    final missing = wanted.length - filled;
    if (filled > 0) {
      db.notifyUpdates({
        const TableUpdate('paragraphs'),
        const TableUpdate('chapters'),
        const TableUpdate('books'),
      });
    }
    if (missing > 0) {
      AppLogger().w(
        '$missing chapters of $bookId found no Japanese on the site',
      );
    }
    return SourceRefillResult(filled: filled, missing: missing);
  }

  /// Fills book [bookId]'s chapters from [chapters], read from a file it has
  /// on this device. Returns how many were filled.
  static Future<int> fillFrom(
    AppDatabase db,
    String bookId,
    List<TranslatableChapter> chapters,
  ) async => _fillFrom(db, chapters, await _lacking(db, bookId));

  static Future<int> _fillFrom(
    AppDatabase db,
    List<TranslatableChapter> chapters,
    List<_Chapter> wanted,
  ) async {
    final byPage = {
      for (final c in chapters)
        if (c.sourceUrl case final url?) pageKey(url): c,
    };
    var filled = 0;
    for (final chapter in wanted) {
      final url = chapter.sourceUrl;
      final byPlace = chapters.elementAtOrNull(chapter.index);
      final found =
          (url == null ? null : byPage[pageKey(url)]) ??
          (byPlace?.title.trim() == chapter.title.trim() ? byPlace : null);
      if (found == null) continue;
      if (await _fill(db, chapter, found.htmlContent)) filled++;
    }
    return filled;
  }

  static Future<bool> _fill(
    AppDatabase db,
    _Chapter chapter,
    String html,
  ) async =>
      html.isNotEmpty &&
      await db.transaction(
        () => fillChapter(db, chapter.id, sourceLinesOf(html)),
      );

  /// Gives the chapter in row [chapterId] the lines of [lines] it lacks.
  ///
  /// The lines it has are found in [lines] by their text, in order, and
  /// take their places there; the author may have put new ones between
  /// them since. Returns false, changing nothing, when one of them is not
  /// found: the author rewrote it, and which translation belongs where
  /// can't be told.
  static Future<bool> fillChapter(
    AppDatabase db,
    int chapterId,
    List<SourceLine> lines,
  ) async {
    final rows = await db.paragraphsDao.rowsOf(chapterId);
    final places = placesIn(
      [for (final row in rows) row.source],
      [for (final line in lines) line.text],
      at: [for (final row in rows) row.position],
    );
    if (places == null) return false;
    await db.paragraphsDao.renumber({
      for (final (i, row) in rows.indexed)
        if (row.position != places[i]) row.id: places[i],
    });
    await db.paragraphsDao.insertLines(chapterId, [
      for (final line in lines) (text: line.text, gapBefore: line.gapBefore),
    ]);
    return true;
  }

  /// Where each of [stored] is among [lines], in order, or null when one
  /// isn't there. Readings and spacing don't count.
  ///
  /// A line the text has several times ("……") is taken where [at] says it
  /// was, moved on as far as the line before it was, when it is there: the
  /// other devices have it in that place too.
  static List<int>? placesIn(
    List<String> stored,
    List<String> lines, {
    required List<int> at,
  }) {
    String bare(String text) =>
        Furigana.strip(text).replaceAll(RegExp(r'[\s　]'), '');
    final wanted = [for (final line in lines) bare(line)];
    final texts = [for (final line in stored) bare(line)];
    List<int>? find({required bool keepPlaces}) {
      final result = <int>[];
      var next = 0;
      var moved = 0;
      for (final (i, text) in texts.indexed) {
        final expected = at[i] + moved;
        final place =
            keepPlaces &&
                expected >= next &&
                expected < wanted.length &&
                wanted[expected] == text
            ? expected
            : wanted.indexOf(text, next);
        if (place < 0) return null;
        result.add(place);
        moved = place - at[i];
        next = place + 1;
      }
      return result;
    }

    return find(keepPlaces: true) ?? find(keepPlaces: false);
  }

  /// A page's address without its host and slashes at the end, so the
  /// same chapter matches on Narou and its R18 host.
  static String pageKey(String url) {
    final uri = Uri.tryParse(url);
    final path = uri?.path ?? url;
    return path.replaceAll(RegExp(r'/+$'), '').toLowerCase();
  }

  /// The chapters some of whose original is not on this device.
  static Future<List<_Chapter>> _lacking(AppDatabase db, String bookId) async {
    final lacking = {
      for (final c in await db.paragraphsDao.countsOf(bookId))
        if (c.lacksSource) c.chapterId,
    };
    if (lacking.isEmpty) return const [];
    return [
      for (final c in await db.chaptersDao.getChaptersByBook(bookId))
        if (lacking.contains(c.id))
          _Chapter(
            id: c.id,
            index: c.chapterIndex,
            title: c.title,
            sourceUrl: c.sourceUrl,
          ),
    ];
  }
}

class _Chapter {
  const _Chapter({
    required this.id,
    required this.index,
    required this.title,
    this.sourceUrl,
  });
  final int id;
  final int index;
  final String title;
  final String? sourceUrl;
}
