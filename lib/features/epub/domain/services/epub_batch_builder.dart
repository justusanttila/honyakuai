import 'dart:isolate';

import '../../../translation/data/models/translatable_chapter.dart';
import '../../../translation/data/models/translation_batch.dart';
import '../../../translation/domain/session/batch_sizing.dart';

part 'epub_batch_builder_metadata_part.dart';
part 'epub_batch_builder_split_part.dart';
part 'epub_batch_builder_batching_part.dart';

/// The size of a piece of a page: its characters, or the answer tokens a
/// [BatchMeasure] expects for it.
typedef PageSize = int Function(String html);

int _characters(String html) => html.length;

/// [EpubBatchBuilder.buildTranslationBatches] with a measure, in another
/// isolate, which gets nothing but these plain values.
Future<List<TranslationBatch>> _buildElsewhere({
  required List<TranslatableChapter> allPages,
  required String? bookTitle,
  required String? bookAuthor,
  required BatchMeasure Function() remake,
  required int titleBatchSizeBytes,
  required bool oneChapterPerContentBatch,
}) => Isolate.run(() {
  final measure = remake();
  return buildTranslationBatchesImpl(
    EpubBatchBuilder(),
    allPages: allPages,
    bookTitle: bookTitle,
    bookAuthor: bookAuthor,
    contentSize: EpubBatchBuilder.measuredSize(measure),
    maxBatchSize: measure.maxAnswerTokens,
    minBatchSize: 0,
    titleBatchSizeBytes: titleBatchSizeBytes,
    oneChapterPerContentBatch: oneChapterPerContentBatch,
  );
});

/// Builds translation batches from translatable chapters
class EpubBatchBuilder {
  TranslationBatch buildMetadataBatch({
    required String bookTitle,
    required String bookAuthor,
    required List<TranslatableChapter> allChapters,
  }) {
    return buildMetadataBatchImpl(
      bookTitle: bookTitle,
      bookAuthor: bookAuthor,
      allChapters: allChapters,
    );
  }

  /// Splits [allPages] into batches. With a [measure], content batches are
  /// sized by the answer tokens it expects, up to its
  /// [BatchMeasure.maxAnswerTokens]; without one by characters, up to
  /// [maxBatchSizeBytes].
  ///
  /// [oneChapterPerContentBatch] (web novels) never puts two chapters in
  /// one batch; a chapter too long for one batch is still split into
  /// parts.
  ///
  /// Measuring tokens takes seconds for a long novel, so with a [measure]
  /// the split runs in another isolate.
  Future<List<TranslationBatch>> buildTranslationBatches({
    required List<TranslatableChapter> allPages,
    String? bookTitle,
    String? bookAuthor,
    BatchMeasure? measure,
    int maxBatchSizeBytes = 10000, // Slightly smaller default for safer batches
    int minBatchSizeBytes = 2000, // Minimum size before combining
    int titleBatchSizeBytes = 3000, // Size limit for title batch
    bool oneChapterPerContentBatch = false,
  }) async {
    if (measure == null) {
      return buildTranslationBatchesImpl(
        this,
        allPages: allPages,
        bookTitle: bookTitle,
        bookAuthor: bookAuthor,
        maxBatchSize: maxBatchSizeBytes,
        minBatchSize: minBatchSizeBytes,
        titleBatchSizeBytes: titleBatchSizeBytes,
        oneChapterPerContentBatch: oneChapterPerContentBatch,
      );
    }
    return _buildElsewhere(
      allPages: allPages,
      bookTitle: bookTitle,
      bookAuthor: bookAuthor,
      remake: measure.remake,
      titleBatchSizeBytes: titleBatchSizeBytes,
      oneChapterPerContentBatch: oneChapterPerContentBatch,
    );
  }

  /// [measure]'s answer tokens, each piece of text measured once.
  static PageSize measuredSize(BatchMeasure measure) {
    final known = <String, int>{};
    return (html) => known[html] ??= measure.answerTokens(html);
  }

  /// Content batches for [pages], numbered from [firstIndex]: whole
  /// chapters are split as [buildTranslationBatches] splits them, pages
  /// that already are parts of a chapter are kept as they are.
  List<TranslationBatch> buildContentBatches({
    required List<TranslatableChapter> pages,
    required BatchMeasure measure,
    required int firstIndex,
    bool oneChapterPerContentBatch = false,
  }) {
    final size = measuredSize(measure);
    return oneChapterPerContentBatch
        ? createOnePagePerBatchImpl(
            pages,
            'content',
            firstIndex,
            size,
            measure.maxAnswerTokens,
          )
        : buildIntelligentContentBatchesImpl(
            pages,
            measure.maxAnswerTokens,
            0,
            firstIndex,
            size,
          );
  }
}
