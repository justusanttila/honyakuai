import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/translation_batch.dart';
import '../../providers/translation_queue_provider.dart';
import '../../providers/translation_state_provider.dart';

/// What a chapter row shows about runs to come: its batch is being
/// translated right now, or it waits, either later in the running
/// translation or in the translation queue.
enum ChapterRunMark { translating, queued }

/// Which of a book's chapters the running translation and the queue will
/// get to, read from state the app already holds (no database reads), so
/// the lazy chapter list can mark every row it builds.
@immutable
class ChapterRunMarks {
  const ChapterRunMarks({
    this.currentBatch,
    this.runBatches = const {},
    this.queuedChapters = const {},
    this.allUntranslatedQueued = false,
    this.metadataQueued = false,
  });

  static const none = ChapterRunMarks();

  /// The batch index the run is translating now.
  final int? currentBatch;

  /// Batch indices the run will still translate, [currentBatch] left out.
  final Set<int> runBatches;

  /// Chapters a queue item names.
  final Set<int> queuedChapters;

  /// Whether a queue item takes every untranslated chapter of the book.
  final bool allUntranslatedQueued;

  /// Whether a queue item takes the title and chapter titles too.
  final bool metadataQueued;

  bool get isEmpty =>
      currentBatch == null &&
      runBatches.isEmpty &&
      queuedChapters.isEmpty &&
      !allUntranslatedQueued &&
      !metadataQueued;

  static int _key(TranslationBatch batch) => batch.batchIndex ?? batch.id;

  /// The mark of a row holding [batches] and [chapters]; [translated] are
  /// the book's translated chapters (those are never queued).
  ChapterRunMark? of({
    required Iterable<TranslationBatch> batches,
    required Iterable<int> chapters,
    required Set<int> translated,
  }) {
    if (isEmpty) return null;
    if (currentBatch != null && batches.any((b) => _key(b) == currentBatch)) {
      return ChapterRunMark.translating;
    }
    if (batches.any((b) => runBatches.contains(_key(b)))) {
      return ChapterRunMark.queued;
    }
    for (final chapter in chapters) {
      if (translated.contains(chapter)) continue;
      if (allUntranslatedQueued || queuedChapters.contains(chapter)) {
        return ChapterRunMark.queued;
      }
    }
    return null;
  }

  /// The metadata row's mark; [translated] says whether it is done.
  ChapterRunMark? ofMetadata(
    TranslationBatch batch, {
    required bool translated,
  }) {
    if (currentBatch != null && _key(batch) == currentBatch) {
      return ChapterRunMark.translating;
    }
    if (runBatches.contains(_key(batch))) return ChapterRunMark.queued;
    if (metadataQueued && !translated) return ChapterRunMark.queued;
    return null;
  }

  /// The untranslated chapters of [batches] that are queued or being
  /// translated, so they can't be chosen again.
  Set<int> busyChapters(List<TranslationBatch> batches, Set<int> translated) {
    if (isEmpty) return const {};
    final busy = <int>{};
    for (final batch in batches) {
      if (batch.batchType == 'metadata') continue;
      final inRun =
          _key(batch) == currentBatch || runBatches.contains(_key(batch));
      for (final chapter in batch.getChapterIndices()) {
        if (translated.contains(chapter)) continue;
        if (inRun ||
            allUntranslatedQueued ||
            queuedChapters.contains(chapter)) {
          busy.add(chapter);
        }
      }
    }
    return busy;
  }

  @override
  bool operator ==(Object other) =>
      other is ChapterRunMarks &&
      other.currentBatch == currentBatch &&
      setEquals(other.runBatches, runBatches) &&
      setEquals(other.queuedChapters, queuedChapters) &&
      other.allUntranslatedQueued == allUntranslatedQueued &&
      other.metadataQueued == metadataQueued;

  @override
  int get hashCode => Object.hash(
    currentBatch,
    runBatches.length,
    queuedChapters.length,
    allUntranslatedQueued,
    metadataQueued,
  );
}

/// [ChapterRunMarks] of one book, from the running translation and the
/// waiting (or running) queue items.
final chapterRunMarksProvider = Provider.family<ChapterRunMarks, String>((
  ref,
  bookId,
) {
  final run = ref.watch(activeRunProvider);
  final items = ref.watch(
    translationQueueProvider.select(
      (queue) => [
        for (final item in queue.items)
          if (item.bookId == bookId && (item.isWaiting || item.isRunning)) item,
      ],
    ),
  );

  int? current;
  var runBatches = const <int>{};
  if (run != null && run.bookId == bookId) {
    final pending = run.pendingBatches ?? const <int>{};
    if (pending.contains(run.currentBatch)) current = run.currentBatch;
    runBatches = {...pending}..remove(current);
  }

  final queued = <int>{};
  var all = false;
  var metadata = false;
  for (final item in items) {
    final chapters = item.chapterIndices;
    if (chapters == null) {
      all = true;
    } else {
      queued.addAll(chapters);
    }
    if (item.translateMetadata) metadata = true;
  }

  return ChapterRunMarks(
    currentBatch: current,
    runBatches: runBatches,
    queuedChapters: queued,
    allUntranslatedQueued: all,
    metadataQueued: metadata,
  );
});
