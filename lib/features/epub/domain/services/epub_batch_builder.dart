import '../../../translation/data/models/translatable_chapter.dart';
import '../../../translation/data/models/translation_batch.dart';

part 'epub_batch_builder_metadata_part.dart';
part 'epub_batch_builder_split_part.dart';
part 'epub_batch_builder_batching_part.dart';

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

  Future<List<TranslationBatch>> buildTranslationBatches({
    required List<TranslatableChapter> allPages,
    String? bookTitle,
    String? bookAuthor,
    int maxBatchSizeBytes = 10000, // Slightly smaller default for safer batches
    int minBatchSizeBytes = 2000, // Minimum size before combining
    int titleBatchSizeBytes = 3000, // Size limit for title batch
    bool oneChapterPerContentBatch = false,
  }) {
    return buildTranslationBatchesImpl(
      this,
      allPages: allPages,
      bookTitle: bookTitle,
      bookAuthor: bookAuthor,
      maxBatchSizeBytes: maxBatchSizeBytes,
      minBatchSizeBytes: minBatchSizeBytes,
      titleBatchSizeBytes: titleBatchSizeBytes,
      oneChapterPerContentBatch: oneChapterPerContentBatch,
    );
  }
}
