import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/text/furigana.dart';
import '../../../core/utils/book_id.dart';
import '../../../services/app_logger.dart';
import '../../paragraphs/domain/source_lines.dart';
import 'syosetu/syosetu_importer.dart';
import 'syosetu/syosetu_pages.dart';
import 'syosetu_html_parser.dart';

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
/// brings the rest: the novel's chapters are downloaded as the import does
/// (into the novel's combined file, which the book then uses), parsed the
/// same way, and each chapter gets the lines it lacks. A chapter is found by
/// its page on the site, or by its place and title for books imported
/// before chapters kept their page.
class WebNovelSourceRefill {
  WebNovelSourceRefill({required this.db, required this.importer});

  final AppDatabase db;
  final Future<SyosetuImporter> Function() importer;

  static final _running = <String, Future<SourceRefillResult>>{};

  /// Whether book [bookId] is having its Japanese downloaded now.
  static bool isRunning(String bookId) => _running.containsKey(bookId);

  /// Whether book [bookId] has chapters waiting for their Japanese.
  Future<bool> needsSource(String bookId) async {
    return (await _lacking(bookId)).isNotEmpty;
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
    final wanted = await _lacking(bookId);
    if (wanted.isEmpty) return SourceRefillResult.nothing;

    // The combined file starts at the book's first chapter, as an import
    // from that chapter makes it, so loading more chapters later lines up.
    final ends = await db
        .customSelect(
          'SELECT MAX(chapter_index) AS last, (SELECT source_url FROM '
          'chapters WHERE book_id = ?1 ORDER BY chapter_index LIMIT 1) '
          'AS first FROM chapters WHERE book_id = ?1',
          variables: [Variable.withString(bookId)],
        )
        .getSingle();
    final first = episodeNumberOf(ends.readNullable<String>('first'));
    final count = (ends.readNullable<int>('last') ?? 0) + 1;

    final sites = await importer();
    var path = sites.combinedFile(novel.fileKey).path;
    var parsed = await _parse(path);
    if (!_hasAll(parsed, wanted)) {
      AppLogger().i('Downloading the Japanese of $bookId from its site');
      final result = await sites.importNovel(
        novel,
        firstEpisode: first ?? 1,
        // As many chapters as the book has.
        maxNewEpisodes: count,
      );
      path = result.outputPath;
      parsed = await _parse(path);
      if (!_hasAll(parsed, wanted) &&
          result.listedEpisodes > result.episodeCount) {
        // Started too early (a Kakuyomu novel names no chapter numbers):
        // the rest of the novel.
        final rest = await sites.importNovel(novel);
        path = rest.outputPath;
        parsed = await _parse(path);
      }
    }

    var filled = 0;
    var missing = 0;
    await db.transaction(() async {
      for (final chapter in wanted) {
        final html = _find(parsed, chapter);
        if (html == null ||
            html.isEmpty ||
            !await fillChapter(db, chapter.id, sourceLinesOf(html))) {
          missing++;
          continue;
        }
        filled++;
      }
      final file = book.epubPath;
      if (file == null || isMissingFilePath(file) || !File(file).existsSync()) {
        await db.booksDao.setPath(bookId, path);
        BookPaths.remember(path, bookId);
      }
    });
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

  /// The novel book [bookId] was imported from: its page on the site, or
  /// its id.
  static SyosetuNovelRef? novelOfBook(String bookId, String? sourceUrl) {
    if (sourceUrl != null) {
      final ref = SyosetuNovelRef.fromUserInput(sourceUrl);
      if (ref != null) return ref;
    }
    if (bookId.startsWith('syosetu-')) {
      return SyosetuNovelRef.fromUserInput(bookId.substring(8));
    }
    if (bookId.startsWith('kakuyomu-')) {
      return SyosetuNovelRef.fromUserInput(bookId.substring(9));
    }
    return null;
  }

  /// A Narou chapter's number from its page (`…/n9669bk/12/`), or null
  /// (Kakuyomu's pages name episodes by id).
  static int? episodeNumberOf(String? url) {
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null || uri.host.contains('kakuyomu')) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) return null;
    return int.tryParse(segments.last);
  }

  /// A page's address without its host and slashes at the end, so the
  /// same chapter matches on Narou and its R18 host.
  static String pageKey(String url) {
    final uri = Uri.tryParse(url);
    final path = uri?.path ?? url;
    return path.replaceAll(RegExp(r'/+$'), '').toLowerCase();
  }

  bool _hasAll(_Parsed? parsed, Iterable<_Chapter> chapters) =>
      parsed != null && chapters.every((c) => _find(parsed, c) != null);

  String? _find(_Parsed? parsed, _Chapter chapter) {
    if (parsed == null) return null;
    final url = chapter.sourceUrl;
    if (url != null && url.isNotEmpty) return parsed.byPage[pageKey(url)];
    // Before chapters kept their page: same place, same title.
    if (chapter.index < parsed.titles.length &&
        parsed.titles[chapter.index].trim() == chapter.title.trim()) {
      return parsed.texts[chapter.index];
    }
    return null;
  }

  static Future<_Parsed?> _parse(String path) async {
    if (!await File(path).exists()) return null;
    return Isolate.run(() async {
      final result = SyosetuHtmlParser().parseContent(
        await File(path).readAsString(),
      );
      return _Parsed(
        byPage: {
          for (final c in result.chapters)
            if (c.sourceUrl != null) pageKey(c.sourceUrl!): c.htmlContent,
        },
        titles: [for (final c in result.chapters) c.title],
        texts: [for (final c in result.chapters) c.htmlContent],
      );
    });
  }

  /// The chapters some of whose original is not on this device.
  Future<List<_Chapter>> _lacking(String bookId) async {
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

class _Parsed {
  const _Parsed({
    required this.byPage,
    required this.titles,
    required this.texts,
  });
  final Map<String, String> byPage;
  final List<String> titles;
  final List<String> texts;
}
