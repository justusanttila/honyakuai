import 'dart:isolate';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../services/app_logger.dart';
import '../../../epub/domain/services/epub_batch_builder.dart';
import '../../data/models/translatable_chapter.dart';
import '../session/batch_sizing.dart';
import 'constants.dart';
import 'cut_tags.dart';

/// What [BatchResplit.run] changed in a book.
class ResplitResult {
  const ResplitResult({this.rewritten = const {}, this.skippedRuns = 0});

  /// Batch numbers whose content changed or that were added or removed.
  final Set<int> rewritten;

  /// Untranslated stretches between translated batches left as they were,
  /// because they would need more batches than they have places for.
  final int skippedRuns;

  bool get changed => rewritten.isNotEmpty;
}

/// Splits a book's untranslated batches again with the size the Max batch
/// size setting gives now, so changing the setting (or translating a
/// chapter again after it) applies to what is still to be translated.
///
/// Translated batches, and batches that have anything else on them (a
/// failed answer, notes, review issues), are left alone. Between them, each
/// stretch of untranslated batches is split again from its chapters: a
/// chapter that lies wholly in the stretch is joined back together and
/// split as a new book would be; a part of a chapter whose other parts are
/// outside it stays as it is.
///
/// Batches keep their numbers. Translated batches never move, and sync
/// can't move a batch from one number to another on the other devices
/// without the numbers clashing on the way, so a stretch reuses its own
/// numbers in order and the unused ones go. The stretch at the end of the
/// book may also take new numbers after the last batch; one between
/// translated batches that would need more batches than it has numbers
/// keeps its old split.
///
/// A web novel's Japanese stays on the device that imported it (each
/// device downloads it from the site again, see `honyakuSyncTables`).
/// After a batch is split again its text no longer belongs to the batch
/// number it had, so a rewritten web novel batch carries [marker], which
/// makes its text sync like any other book's.
class BatchResplit {
  BatchResplit(this.db);

  final AppDatabase db;

  /// Marks a web novel batch whose text was split again by this device.
  static const marker = '<!-- honyakuai-resplit -->';

  static final _running = <String, Future<ResplitResult>>{};

  /// What each book's untranslated batches were when they were last found
  /// split as the setting asks, so opening the book again doesn't measure
  /// them all again.
  static final _settled = <String, String>{};

  /// Splits book [bookId]'s untranslated batches again with [measure].
  /// One call runs at a time per book; another waits for it and runs after.
  Future<ResplitResult> run(String bookId, BatchMeasure measure) {
    final previous = _running[bookId];
    final next = (previous ?? Future.value(const ResplitResult())).then(
      (_) => _run(bookId, measure),
    );
    final tracked = next.whenComplete(() {
      if (identical(_running[bookId], next)) _running.remove(bookId);
    });
    _running[bookId] = next;
    return tracked;
  }

  Future<ResplitResult> _run(String bookId, BatchMeasure measure) async {
    final book = await db.booksDao.getBook(bookId);
    if (book == null) return const ResplitResult();
    final webNovel =
        book.inputStyle == 'syosetu_html' ||
        bookId.startsWith('syosetu-') ||
        bookId.startsWith('kakuyomu-');

    final batches = await _batches(bookId);
    if (batches.isEmpty) return const ResplitResult();
    final lastIndex = batches.last.index;

    // How many places in batches each chapter has, in the whole book.
    final placesOfChapter = <int, int>{};
    for (final batch in batches) {
      for (final page in batch.pages) {
        placesOfChapter.update(page.chapterId, (n) => n + 1, ifAbsent: () => 1);
      }
    }

    final runs = <List<_StoredBatch>>[];
    var current = <_StoredBatch>[];
    for (final batch in batches) {
      if (batch.editable) {
        current.add(batch);
      } else if (current.isNotEmpty) {
        runs.add(current);
        current = [];
      }
    }
    if (current.isNotEmpty) runs.add(current);

    final signature = [
      measure.maxAnswerTokens,
      measure.languages,
      webNovel,
      for (final run in runs)
        for (final b in run) '${b.id}:${b.index}:${b.text.hashCode}',
    ].join('|');
    if (_settled[bookId] == signature) return const ResplitResult();

    final pagesOfRuns = [
      for (final run in runs) _pagesOf(run, placesOfChapter, webNovel),
    ];
    // Measuring takes seconds for a long novel: another isolate does it.
    final input = [
      for (final pages in pagesOfRuns) [for (final p in pages) p.page],
    ];
    final splits = await _splitElsewhere(input, measure.remake, webNovel);

    final rewritten = <int>{};
    var skipped = 0;
    var nextIndex = lastIndex + 1;
    for (final (r, run) in runs.indexed) {
      final pages = pagesOfRuns[r];
      final freshPages = splits[r];
      if (_sameSplit(run, freshPages)) continue;

      final atEnd = run.last.index == lastIndex;
      if (freshPages.length > run.length && !atEnd) {
        skipped++;
        continue;
      }

      final chapterIds = {for (final p in pages) p.chapterIndex: p.chapterId};
      await db.transaction(() async {
        final oldIds = [for (final b in run) b.id];
        await db.customStatement(
          'DELETE FROM chapter_batch_junction WHERE batch_id IN '
          '(${List.filled(oldIds.length, '?').join(', ')})',
          oldIds,
        );
        for (var i = 0; i < freshPages.length; i++) {
          var text = freshPages[i]
              .map((page) => page.htmlContent)
              .join(batchPageSeparator);
          if (webNovel) text = '$marker\n$text';
          int batchId;
          if (i < run.length) {
            batchId = run[i].id;
            rewritten.add(run[i].index);
            await db.customStatement(
              'UPDATE batches SET original_text = ? WHERE id = ?',
              [text, batchId],
            );
          } else {
            rewritten.add(nextIndex);
            batchId = await db.batchesDao.insertBatch(
              BatchesCompanion.insert(
                bookId: bookId,
                batchIndex: nextIndex++,
                batchType: 'content',
                originalText: text,
                translatedText: '',
              ),
            );
          }
          for (var order = 0; order < freshPages[i].length; order++) {
            final (chapterIndex, part) = _chapterPart(freshPages[i][order].id);
            await db
                .into(db.chapterBatchJunction)
                .insert(
                  ChapterBatchJunctionCompanion.insert(
                    chapterId: chapterIds[chapterIndex]!,
                    batchId: batchId,
                    sequenceOrder: order,
                    partNumber: Value(part),
                  ),
                );
          }
        }
        for (final unused in run.skip(freshPages.length)) {
          rewritten.add(unused.index);
          await db.customStatement('DELETE FROM batches WHERE id = ?', [
            unused.id,
          ]);
        }
      });
    }

    // Once nothing is left to change, the same batches need no measuring.
    if (rewritten.isEmpty) _settled[bookId] = signature;
    if (rewritten.isNotEmpty) {
      db.notifyUpdates({
        const TableUpdate('batches'),
        const TableUpdate('chapter_batch_junction'),
      });
      AppLogger().i(
        'Split ${rewritten.length} untranslated batches of $bookId again '
        '(up to ${measure.maxAnswerTokens} answer tokens each)',
      );
    }
    if (skipped > 0) {
      AppLogger().i(
        'Kept the split of $skipped untranslated stretches of $bookId: '
        'they would need more batches than they have places for',
      );
    }
    return ResplitResult(rewritten: rewritten, skippedRuns: skipped);
  }

  /// The book's batches in order, each with its pages and their chapters.
  Future<List<_StoredBatch>> _batches(String bookId) async {
    final rows = await db
        .customSelect(
          'SELECT id, batch_index, batch_type, is_translated, original_text, '
          'translated_text, translated_markdown, issues FROM batches '
          'WHERE book_id = ? ORDER BY batch_index',
          variables: [Variable.withString(bookId)],
        )
        .get();
    final links = await db
        .customSelect(
          'SELECT j.batch_id, j.part_number, c.id AS chapter_id, '
          'c.chapter_index, c.title, c.html_prefix, c.html_suffix, '
          'c.source_href, c.original_filename, c.source_url '
          'FROM chapter_batch_junction j '
          'JOIN chapters c ON c.id = j.chapter_id '
          'JOIN batches b ON b.id = j.batch_id '
          'WHERE b.book_id = ? ORDER BY b.batch_index, j.sequence_order',
          variables: [Variable.withString(bookId)],
        )
        .get();
    final linksOf = <int, List<QueryRow>>{};
    for (final link in links) {
      linksOf.putIfAbsent(link.read<int>('batch_id'), () => []).add(link);
    }

    return [
      for (final row in rows)
        _StoredBatch.from(row, linksOf[row.read<int>('id')] ?? const []),
    ];
  }

  /// The pages of [run] to split again: each chapter whose every place is
  /// in [run] joined back into one page, other parts as they are.
  List<_RunPage> _pagesOf(
    List<_StoredBatch> run,
    Map<int, int> placesOfChapter,
    bool webNovel,
  ) {
    final inRun = <int, int>{};
    for (final batch in run) {
      for (final page in batch.pages) {
        inRun.update(page.chapterId, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final pages = <_RunPage>[];
    final whole = <int, _RunPage>{};
    for (final batch in run) {
      for (final page in batch.pages) {
        final complete =
            inRun[page.chapterId] == placesOfChapter[page.chapterId];
        if (!complete) {
          pages.add(page);
          continue;
        }
        final joined = whole[page.chapterId];
        if (joined == null) {
          final first = page.asWholeChapter();
          whole[page.chapterId] = first;
          pages.add(first);
        } else {
          joined.append(page.html, webNovel: webNovel);
        }
      }
    }
    return pages;
  }

  /// Whether [fresh] splits [run] exactly as it is split now.
  static bool _sameSplit(
    List<_StoredBatch> run,
    List<List<TranslatableChapter>> fresh,
  ) {
    if (run.length != fresh.length) return false;
    for (var i = 0; i < run.length; i++) {
      final old = run[i].pages;
      if (old.length != fresh[i].length) return false;
      for (var j = 0; j < old.length; j++) {
        final (chapterIndex, part) = _chapterPart(fresh[i][j].id);
        if (old[j].chapterIndex != chapterIndex || old[j].part != part) {
          return false;
        }
        if (old[j].html.trim() != fresh[i][j].htmlContent.trim()) return false;
      }
    }
    return true;
  }

  static (int, int?) _chapterPart(String pageId) {
    final match = RegExp(r'^ch_(\d+)(?:_part_(\d+))?$').firstMatch(pageId)!;
    final part = match.group(2);
    return (int.parse(match.group(1)!), part == null ? null : int.parse(part));
  }
}

/// The pages of each run in [runs] split into batches in another isolate,
/// which gets nothing but these plain values.
Future<List<List<List<TranslatableChapter>>>> _splitElsewhere(
  List<List<TranslatableChapter>> runs,
  BatchMeasure Function() remake,
  bool webNovel,
) => Isolate.run(() {
  final measure = remake();
  return [
    for (final pages in runs)
      [
        for (final b in EpubBatchBuilder().buildContentBatches(
          pages: pages,
          measure: measure,
          firstIndex: 0,
          oneChapterPerContentBatch: webNovel,
        ))
          b.chapters,
      ],
  ];
});

class _StoredBatch {
  _StoredBatch(
    this.id,
    this.index,
    this.type,
    this.editable,
    this.pages,
    this.text,
  );

  factory _StoredBatch.from(QueryRow row, List<QueryRow> links) {
    final id = row.read<int>('id');
    final index = row.read<int>('batch_index');
    final type = row.read<String>('batch_type');
    final text = row.read<String>('original_text');
    final htmls = _withoutMarker(text).split(batchPageSeparatorRegex);
    final pages = [
      if (htmls.length == links.length)
        for (var i = 0; i < links.length; i++)
          _RunPage.from(links[i], htmls[i]),
    ];
    final untouched =
        !row.read<bool>('is_translated') &&
        row.read<String>('translated_text').isEmpty &&
        row.read<String>('translated_markdown') == '[]' &&
        row.read<String>('issues') == '[]';
    return _StoredBatch(
      id,
      index,
      type,
      type == 'content' &&
          untouched &&
          // Not a web novel batch still waiting for its Japanese, nor one
          // whose pages don't match its chapters.
          text.trim().isNotEmpty &&
          links.isNotEmpty &&
          pages.length == links.length,
      pages,
      text,
    );
  }

  /// [text] without the marker of a web novel batch split again. Such text
  /// may have been joined with line breaks in the middle of a tag or a
  /// sentence, where the chapter had none: they go too.
  static String _withoutMarker(String text) {
    if (!text.contains(BatchResplit.marker)) return text;
    return CutTags.join(
      text.replaceFirst(BatchResplit.marker, '').trimLeft(),
    ).replaceAll(_strayBreak, '');
  }

  static final _strayBreak = RegExp(r'(?<=[^>\s])\n(?=[^<\s])');

  final int id;
  final int index;
  final String type;
  final bool editable;
  final List<_RunPage> pages;

  /// The stored text, with the pages' separators.
  final String text;
}

/// A page of a batch: a chapter, or part [part] of one.
class _RunPage {
  _RunPage(this.chapterId, this.chapterIndex, this.part, this.row, this.html);

  factory _RunPage.from(QueryRow link, String html) => _RunPage(
    link.read<int>('chapter_id'),
    link.read<int>('chapter_index'),
    link.readNullable<int>('part_number'),
    link,
    html,
  );

  final int chapterId;
  final int chapterIndex;
  final int? part;
  final QueryRow row;
  String html;

  /// This page as the start of its whole chapter, the chapter's other
  /// parts to be [append]ed in order.
  _RunPage asWholeChapter() =>
      _RunPage(chapterId, chapterIndex, null, row, html);

  /// The parts were cut from the chapter's text without losing anything
  /// but the line breaks around a cut, which HTML doesn't need. A web
  /// novel's chapter has none: older versions cut it anywhere, also in a
  /// tag or a sentence, so its parts go together as they are.
  void append(String more, {required bool webNovel}) =>
      html = webNovel ? '$html$more' : '$html\n$more';

  TranslatableChapter get page => TranslatableChapter(
    id: part == null
        ? 'ch_${chapterIndex.toString().padLeft(3, '0')}'
        : 'ch_${chapterIndex.toString().padLeft(3, '0')}_part_$part',
    title: row.read<String>('title'),
    htmlContent: html,
    htmlPrefix: row.read<String>('html_prefix'),
    htmlSuffix: row.read<String>('html_suffix'),
    originalFilename: row.readNullable<String>('original_filename'),
    pageType: 'chapter',
    sourceHref: row.read<String>('source_href'),
    sourceUrl: row.readNullable<String>('source_url'),
  );
}
