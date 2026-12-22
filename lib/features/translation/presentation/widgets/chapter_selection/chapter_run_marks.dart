import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/translation_batch.dart';
import '../../providers/translation_queue_provider.dart';
import '../../providers/translation_state_provider.dart';

/// What a chapter row shows about runs to come: it is being translated
/// right now, or it waits, either later in the running translation or in
/// the translation queue.
enum ChapterRunMark { translating, queued }

/// Which of a book's chapters the running translation and the queue will
/// get to, read from state the app already holds (no database reads), so
/// the lazy chapter list can mark every row it builds.
@immutable
class ChapterRunMarks {
  const ChapterRunMarks({
    this.current = const {},
    this.waiting = const {},
    this.queuedChapters = const {},
    this.allUntranslatedQueued = false,
    this.metadataQueued = false,
  });

  static const none = ChapterRunMarks();

  /// The chapters the run is translating now, by index
  /// ([bookDetailsIndex] for the book details).
  final Set<int> current;

  /// The chapters the run will still translate, [current] left out.
  final Set<int> waiting;

  /// Chapters a queue item names.
  final Set<int> queuedChapters;

  /// Whether a queue item takes every untranslated chapter of the book.
  final bool allUntranslatedQueued;

  /// Whether a queue item takes the title and chapter titles too.
  final bool metadataQueued;

  bool get isEmpty =>
      current.isEmpty &&
      waiting.isEmpty &&
      queuedChapters.isEmpty &&
      !allUntranslatedQueued &&
      !metadataQueued;

  /// The mark of the chapter at [chapterIndex]; one that is [translated] is
  /// never queued.
  ChapterRunMark? of(int chapterIndex, {required bool translated}) {
    if (current.contains(chapterIndex)) return ChapterRunMark.translating;
    if (waiting.contains(chapterIndex)) return ChapterRunMark.queued;
    return !translated &&
            (allUntranslatedQueued || queuedChapters.contains(chapterIndex))
        ? ChapterRunMark.queued
        : null;
  }

  /// The metadata row's mark; [translated] says whether it is done.
  ChapterRunMark? ofMetadata({required bool translated}) {
    if (current.contains(bookDetailsIndex)) return ChapterRunMark.translating;
    if (waiting.contains(bookDetailsIndex)) return ChapterRunMark.queued;
    return metadataQueued && !translated ? ChapterRunMark.queued : null;
  }

  /// Those of [chapters] that are untranslated and queued or being
  /// translated, so they can't be chosen again.
  Set<int> busyChapters(Iterable<int> chapters, Set<int> translated) => isEmpty
      ? const {}
      : {
          for (final chapter in chapters)
            if (!translated.contains(chapter) &&
                of(chapter, translated: false) != null)
              chapter,
        };

  @override
  bool operator ==(Object other) =>
      other is ChapterRunMarks &&
      setEquals(other.current, current) &&
      setEquals(other.waiting, waiting) &&
      setEquals(other.queuedChapters, queuedChapters) &&
      other.allUntranslatedQueued == allUntranslatedQueued &&
      other.metadataQueued == metadataQueued;

  @override
  int get hashCode => Object.hash(
    current.length,
    waiting.length,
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

  final here = run != null && run.bookId == bookId;
  final pending = here ? run.pendingChapters ?? const <int>{} : const <int>{};
  final current = here
      ? run.currentChapters.intersection(pending)
      : const <int>{};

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
    current: current,
    waiting: pending.difference(current),
    queuedChapters: queued,
    allUntranslatedQueued: all,
    metadataQueued: metadata,
  );
});
