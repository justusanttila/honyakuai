import '../../data/models/translation_batch.dart';

/// Which of a book's batches a run translates.
class RunBatchSelection {
  const RunBatchSelection({required this.batches, required this.toReset});

  /// The batches to translate, in order: the book details first when
  /// asked for, then the chosen chapters' batches (only the chosen
  /// chapters of each).
  final List<TranslationBatch> batches;

  /// Translated batches the user chose to translate again; their old
  /// translation is cleared before the run.
  final List<TranslationBatch> toReset;

  /// Picks the batches of [allBatches] for a run.
  ///
  /// [chapterIndices] are the chapters chosen, or every chapter when
  /// [wholeBook]. The book details batch comes first when
  /// [translateMetadata] and it isn't translated yet. [onlyBatchIds] (a
  /// retry) keeps just those batches. Of the rest, failed ([failed]) and
  /// untranslated batches are taken; a translated one is skipped when
  /// [skipTranslated], and otherwise translated again.
  factory RunBatchSelection.pick({
    required List<TranslationBatch> allBatches,
    required Iterable<int> chapterIndices,
    required bool wholeBook,
    required bool translateMetadata,
    required Set<int> translated,
    required Set<int> failed,
    Set<int>? onlyBatchIds,
    bool skipTranslated = false,
  }) {
    int indexOf(TranslationBatch b) => b.batchIndex ?? b.id;
    final chosen = wholeBook
        ? {
            for (final batch in allBatches)
              if (batch.batchType != 'metadata') ...batch.getChapterIndices(),
          }
        : chapterIndices.toSet();

    final selected = <TranslationBatch>[];
    if (translateMetadata) {
      final metadata = allBatches
          .where((b) => b.batchType == 'metadata')
          .firstOrNull;
      if (metadata != null && !translated.contains(indexOf(metadata))) {
        selected.add(metadata);
      }
    }
    for (final batch in allBatches) {
      if (batch.batchType == 'metadata') continue;
      final part = batch.filterByChapterIndices(chosen);
      if (part.chapters.isNotEmpty) selected.add(part);
    }
    if (onlyBatchIds != null) {
      selected.removeWhere((b) => !onlyBatchIds.contains(b.id));
    }

    final batches = <TranslationBatch>[];
    final toReset = <TranslationBatch>[];
    for (final batch in selected) {
      if (failed.contains(batch.id) || !translated.contains(indexOf(batch))) {
        batches.add(batch);
      } else if (!skipTranslated) {
        toReset.add(batch);
        batches.add(batch);
      }
    }
    return RunBatchSelection(batches: batches, toReset: toReset);
  }
}
