import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/book_id.dart';
import '../../../services/app_logger.dart';
import 'syosetu/syosetu_importer.dart';
import 'syosetu/syosetu_pages.dart';
import 'syosetu_html_parser.dart';

/// What [WebNovelSourceRefill.run] did.
class SourceRefillResult {
  const SourceRefillResult({required this.filled, required this.missing});

  /// Batches that got their Japanese back.
  final int filled;

  /// Batches still without it: their chapters are no longer on the site,
  /// or the site's text didn't match the book's chapters.
  final int missing;

  static const nothing = SourceRefillResult(filled: 0, missing: 0);
}

/// Downloads a synced web novel's Japanese from its site again.
///
/// Sync leaves a web novel's Japanese (`batches.original_text`) on the
/// device that imported it (see `honyakuSyncTables`): the site has it, and
/// it would be most of what the cloud holds of the novel. Another device
/// gets the chapters, the translations and the batches with an empty
/// source, and this fills it: the novel's chapters are downloaded as the
/// import does (into the novel's combined file, which the book then uses),
/// parsed the same way, and each empty batch gets the text of its
/// chapters again. A chapter is found by its page on the site, or by its
/// place and title for books imported before chapters kept their page.
///
/// An empty batch holds whole chapters, so the text comes out as the
/// import made it: a batch with part of a long chapter, or one split again
/// after the Max batch size changed, syncs its Japanese instead.
class WebNovelSourceRefill {
  WebNovelSourceRefill({required this.db, required this.importer});

  final AppDatabase db;
  final Future<SyosetuImporter> Function() importer;

  static const _separator = '\n\n<!-- PAGE_SEPARATOR -->\n\n';

  static final _running = <String, Future<SourceRefillResult>>{};

  /// Whether book [bookId] is having its Japanese downloaded now.
  static bool isRunning(String bookId) => _running.containsKey(bookId);

  /// Whether book [bookId] has batches waiting for their Japanese.
  Future<bool> needsSource(String bookId) async {
    final row = await db
        .customSelect(
          'SELECT EXISTS (SELECT 1 FROM batches WHERE book_id = ? AND '
          "batch_type <> 'metadata' AND original_text = '') AS any",
          variables: [Variable.withString(bookId)],
        )
        .getSingle();
    return row.read<bool>('any');
  }

  /// Fills book [bookId]'s empty batches from its site. Runs once at a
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
    final wanted = await _emptyBatches(bookId);
    if (wanted.isEmpty) return SourceRefillResult.nothing;

    final chapters = {
      for (final batch in wanted)
        for (final chapter in batch.chapters) chapter.index: chapter,
    };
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
    if (!_hasAll(parsed, chapters.values)) {
      AppLogger().i('Downloading the Japanese of $bookId from its site');
      final result = await sites.importNovel(
        novel,
        firstEpisode: first ?? 1,
        // As many chapters as the book has.
        maxNewEpisodes: count,
      );
      path = result.outputPath;
      parsed = await _parse(path);
      if (!_hasAll(parsed, chapters.values) &&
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
      for (final batch in wanted) {
        final texts = [
          for (final chapter in batch.chapters) _find(parsed, chapter),
        ];
        if (batch.split || texts.any((t) => t == null || t.isEmpty)) {
          missing++;
          continue;
        }
        // Only where it is still empty: a device that just imported the
        // same chapters keeps its own.
        await db.customStatement(
          "UPDATE batches SET original_text = ? WHERE id = ? AND "
          "original_text = ''",
          [texts.join(_separator), batch.id],
        );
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
        const TableUpdate('batches'),
        const TableUpdate('books'),
      });
    }
    if (missing > 0) {
      AppLogger().w(
        '$missing batches of $bookId found no Japanese on the site',
      );
    }
    return SourceRefillResult(filled: filled, missing: missing);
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

  Future<List<_Batch>> _emptyBatches(String bookId) async {
    final rows = await db
        .customSelect(
          'SELECT b.id AS batch, c.chapter_index AS idx, c.title AS title, '
          'c.source_url AS url, j.part_number AS part '
          'FROM batches b '
          'JOIN chapter_batch_junction j ON j.batch_id = b.id '
          'JOIN chapters c ON c.id = j.chapter_id '
          "WHERE b.book_id = ? AND b.batch_type <> 'metadata' "
          "AND b.original_text = '' "
          'ORDER BY b.batch_index, j.sequence_order',
          variables: [Variable.withString(bookId)],
        )
        .get();
    final batches = <int, _Batch>{};
    for (final row in rows) {
      final batch = batches.putIfAbsent(
        row.read<int>('batch'),
        () => _Batch(row.read<int>('batch')),
      );
      batch.chapters.add(
        _Chapter(
          index: row.read<int>('idx'),
          title: row.read<String>('title'),
          sourceUrl: row.readNullable<String>('url'),
        ),
      );
      if (row.readNullable<int>('part') != null) batch.split = true;
    }
    return batches.values.toList();
  }
}

class _Batch {
  _Batch(this.id);
  final int id;
  final chapters = <_Chapter>[];

  /// Holds part of a chapter, which web novel imports don't make: its text
  /// can't be told apart from the chapter's.
  bool split = false;
}

class _Chapter {
  const _Chapter({required this.index, required this.title, this.sourceUrl});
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
