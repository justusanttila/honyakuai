import '../../../../../services/app_logger.dart';
import '../../../../translation/data/models/translation_batch.dart';

class ChapterSelectionDisplayItem {
  final bool isBatchLevel;
  final bool isMetadata;
  final String label;
  final TranslationBatch? batch;
  final List<TranslationBatch> batches;
  final List<int> chapterIndices;

  ChapterSelectionDisplayItem({
    required this.isBatchLevel,
    this.isMetadata = false,
    required this.label,
    this.batch,
    this.batches = const [],
    required this.chapterIndices,
  });
}

/// Parse chapter index from chapter ID.
/// Handles formats: ch_000, front_000, ch_000_part_1, chapter_X, page_X.
int? parseChapterIndex(String chapterId) {
  try {
    final cleanId = chapterId.split('_part_').first;
    final match = RegExp(r'(?:ch_|front_|chapter_|page_)?(\d+)').firstMatch(cleanId);
    if (match != null && match.group(1) != null) {
      return int.parse(match.group(1)!);
    }

    return int.tryParse(cleanId);
  } catch (e) {
    AppLogger().w('Failed to parse chapter index from ID: $chapterId');
    return null;
  }
}

List<ChapterSelectionDisplayItem> groupItemsForDisplay(
  List<TranslationBatch> batches,
) {
  final items = <ChapterSelectionDisplayItem>[];

  final chapterToBatches = <int, List<TranslationBatch>>{};
  final batchToChapters = <TranslationBatch, List<int>>{};

  for (final batch in batches) {
    final chapterIndices = <int>[];
    for (final chapter in batch.chapters) {
      final index = parseChapterIndex(chapter.id);
      if (index != null) {
        chapterIndices.add(index);
        chapterToBatches.putIfAbsent(index, () => []).add(batch);
      }
    }
    batchToChapters[batch] = chapterIndices.toSet().toList();
  }

  final processedChapters = <int>{};
  final processedBatches = <TranslationBatch>{};

  for (final batch in batches) {
    if (batch.batchType == 'metadata') {
      items.add(ChapterSelectionDisplayItem(
        isBatchLevel: false,
        isMetadata: true,
        label: batch.label,
        batch: batch,
        chapterIndices: const [],
      ));
      processedBatches.add(batch);
    }
  }

  for (final batch in batches) {
    if (processedBatches.contains(batch)) continue;

    final chapterIndices = batchToChapters[batch] ?? [];

    if (chapterIndices.length > 1) {
      items.add(ChapterSelectionDisplayItem(
        isBatchLevel: true,
        label: batch.label,
        batch: batch,
        chapterIndices: chapterIndices,
      ));
      processedBatches.add(batch);
      processedChapters.addAll(chapterIndices);
    } else if (chapterIndices.length == 1) {
      final chapterIndex = chapterIndices.first;

      if (processedChapters.contains(chapterIndex)) continue;

      final batchesForChapter = chapterToBatches[chapterIndex] ?? [];

      if (batchesForChapter.length > 1) {
        final firstChapter = batch.chapters.firstWhere(
          (ch) => parseChapterIndex(ch.id) == chapterIndex,
        );

        items.add(ChapterSelectionDisplayItem(
          isBatchLevel: false,
          label: firstChapter.title,
          chapterIndices: [chapterIndex],
          batches: batchesForChapter,
        ));

        processedChapters.add(chapterIndex);
        processedBatches.addAll(batchesForChapter);
      } else {
        final chapter = batch.chapters.first;
        items.add(ChapterSelectionDisplayItem(
          isBatchLevel: false,
          label: chapter.title,
          chapterIndices: [chapterIndex],
          batches: [batch],
        ));

        processedChapters.add(chapterIndex);
        processedBatches.add(batch);
      }
    }
  }

  return items;
}
