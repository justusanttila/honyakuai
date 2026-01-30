import 'translatable_chapter.dart';

/// Represents a batch of content to be translated together
class TranslationBatch {
  final int id; // Batch index (0 = front matter, 1+ = chapters)
  final String label; // Display name: "Front Matter" or "Chapter 1", etc.
  final List<String> pageIds; // IDs of all pages in this batch
  final List<TranslatableChapter> chapters; // The actual chapters in this batch
  final int pageCount;
  final int
      approxContentLength; // Sum of htmlContent lengths for cost estimation
  final String batchType; // 'metadata' or 'content'
  final int? batchIndex; // Persisted batch index from database
  final int? dbId; // Database primary key

  const TranslationBatch({
    required this.id,
    required this.label,
    required this.pageIds,
    required this.chapters,
    required this.pageCount,
    required this.approxContentLength,
    this.batchType = 'content',
    this.batchIndex,
    this.dbId,
  });

  @override
  String toString() => '$label ($pageCount page${pageCount > 1 ? 's' : ''})';

  /// Extract chapter indices from all chapters in this batch
  /// Parses indices from chapter IDs (e.g., "chapter_5" -> 5)
  List<int> getChapterIndices() {
    return chapters
        .map((ch) => _parseChapterIndex(ch.id))
        .where((index) => index != null)
        .cast<int>()
        .toList();
  }

  /// Create a new batch containing only chapters with specified indices
  TranslationBatch filterByChapterIndices(Set<int> chapterIndices) {
    final filteredChapters = chapters.where((ch) {
      final index = _parseChapterIndex(ch.id);
      return index != null && chapterIndices.contains(index);
    }).toList();

    return TranslationBatch(
      id: id,
      label: label,
      pageIds: filteredChapters.map((ch) => ch.id).toList(),
      chapters: filteredChapters,
      pageCount: filteredChapters.length,
      approxContentLength: filteredChapters.fold<int>(
        0,
        (sum, ch) => sum + ch.htmlContent.length,
      ),
      batchType: batchType,
      batchIndex: batchIndex,
      dbId: dbId,
    );
  }

  /// Parse chapter index from chapter ID
  /// Handles formats: ch_000, front_000, ch_000_part_1, chapter_X, page_X
  static int? _parseChapterIndex(String chapterId) {
    try {
      // Remove _part_X suffix if present
      String cleanId = chapterId.split('_part_').first;

      // Extract numeric portion using regex
      // Matches: ch_123, front_456, chapter_789, page_012, or just numbers
      final match =
          RegExp(r'(?:ch_|front_|chapter_|page_)?(\d+)').firstMatch(cleanId);
      if (match != null && match.group(1) != null) {
        return int.parse(match.group(1)!);
      }

      // Try direct integer parse as fallback
      return int.tryParse(cleanId);
    } catch (e) {
      return null;
    }
  }
}
