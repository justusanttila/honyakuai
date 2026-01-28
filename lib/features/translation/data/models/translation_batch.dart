import 'translatable_chapter.dart';

/// Represents a batch of content to be translated together
class TranslationBatch {
  final int id; // Batch index (0 = front matter, 1+ = chapters)
  final String label; // Display name: "Front Matter" or "Chapter 1", etc.
  final List<String> pageIds; // IDs of all pages in this batch
  final List<TranslatableChapter> chapters; // The actual chapters in this batch
  final int pageCount;
  final int approxContentLength; // Sum of htmlContent lengths for cost estimation
  final String batchType; // 'metadata' or 'content'

  const TranslationBatch({
    required this.id,
    required this.label,
    required this.pageIds,
    required this.chapters,
    required this.pageCount,
    required this.approxContentLength,
    this.batchType = 'content',
  });

  @override
  String toString() => '$label ($pageCount page${pageCount > 1 ? 's' : ''})';
}
