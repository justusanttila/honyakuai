import '../../data/repositories/translation_repository.dart';
import '../../../../services/app_logger.dart';
import 'constants.dart';

/// Utility class for reconstructing chapter content from batches
class BatchReconstructor {
  final TranslationRepository repository;

  BatchReconstructor({required this.repository});

  /// Reconstruct full chapter content from multiple batches (for split chapters)
  /// Returns the concatenated translated text from all batches for this chapter
  Future<String> reconstructChapterContent(int chapterId) async {
    // Get all batches for this chapter
    final junctions = await repository.getJunctionsForChapter(chapterId);

    if (junctions.isEmpty) {
      AppLogger().w('No batches found for chapter $chapterId');
      return '';
    }

    // Sort by part number (null parts come first)
    junctions.sort((a, b) {
      final aPart = a.partNumber ?? 0;
      final bPart = b.partNumber ?? 0;
      return aPart.compareTo(bPart);
    });

    // Get all batches and extract their translated content
    final parts = <String>[];
    for (final junction in junctions) {
      final batch = await repository.getBatchesForChapter(chapterId).then(
            (batches) => batches.firstWhere((b) => b.id == junction.batchId),
          );

      if (batch.isTranslated) {
        parts.add(batch.translatedText);
      }
    }

    // Concatenate all parts
    final joined = parts.join('\n\n');
    if (joined.trim().isEmpty) {
      throw Exception('No translated parts found for chapter $chapterId');
    }
    return joined;
  }

  /// Split a multi-chapter batch back to individual chapters
  /// Returns a map of chapterId -> translated content
  Future<Map<int, String>> splitBatchToChapters(int batchId) async {
    // Get the batch
    final batch = await repository.getBatchById(batchId);

    if (batch == null) {
      AppLogger().w('Batch $batchId not found');
      return {};
    }

    if (!batch.isTranslated) {
      AppLogger().w('Batch $batchId is not translated yet');
      return {};
    }

    // Get all chapters in this batch
    final junctions = await repository.getJunctionsForBatch(batchId);

    if (junctions.isEmpty) {
      AppLogger().w('No chapters found for batch $batchId');
      return {};
    }

    // If there's only one chapter, return the entire translated text
    if (junctions.length == 1) {
      return {junctions.first.chapterId: batch.translatedText};
    }

    // For multiple chapters in one batch, we need to split the translated text
    // This is complex because we need to know where each chapter starts/ends
    // For now, we'll use a heuristic: split by double newlines or chapter markers
    final translatedText = batch.translatedText;

    // Sort junctions by sequence order
    junctions.sort((a, b) => a.sequenceOrder.compareTo(b.sequenceOrder));

    // Try to split by common separators
    final parts = _splitTranslatedText(translatedText, junctions.length);

    final result = <int, String>{};
    for (int i = 0; i < junctions.length && i < parts.length; i++) {
      result[junctions[i].chapterId] = parts[i];
    }

    return result;
  }

  /// Helper method to split translated text into parts
  /// This is a heuristic approach - ideally the translation engine would mark boundaries
  List<String> _splitTranslatedText(String text, int numParts) {
    // 1. Try PAGE_SEPARATOR comment first (new format – most reliable)
    if (batchPageSeparatorRegex.hasMatch(text)) {
      final parts = text.split(batchPageSeparatorRegex);
      if (parts.length >= numParts) {
        return parts.take(numParts).toList();
      }
    }

    // 2. Fallback: triple newline (old batches stored with \n\n\n between pages)
    final parts = text.split('\n\n\n');

    if (parts.length >= numParts) {
      return parts.take(numParts).toList();
    }

    // 3. Last resort: return the whole text for the first part
    AppLogger().w(
      'Could not split batch text into $numParts parts. '
      'Returning whole text for first chapter.',
    );
    return [text];
  }

  /// Get the complete chapter content ready for export
  /// Handles both split chapters (multiple batches) and combined chapters (multiple chapters in one batch)
  Future<ChapterExportData> getChapterForExport({
    required int chapterId,
    required String bookId,
  }) async {
    // Get chapter metadata
    final chapters = await repository.getChaptersByBook(bookId);
    final chapter = chapters.firstWhere((c) => c.id == chapterId);

    // Get all batches for this chapter
    final junctions = await repository.getJunctionsForChapter(chapterId);

    if (junctions.isEmpty) {
      // Legacy fallback: if no batch links exist but translatedHtml is present,
      // export from the chapter row.
      if (chapter.translatedHtml != null && chapter.translatedHtml!.isNotEmpty) {
        return ChapterExportData(
          chapterIndex: chapter.chapterIndex,
          title: chapter.title,
          translatedTitle: chapter.translatedTitle,
          translatedBody: chapter.translatedHtml!,
          htmlPrefix: chapter.htmlPrefix,
          htmlSuffix: chapter.htmlSuffix,
          sourceHref: chapter.sourceHref,
          originalFilename: chapter.originalFilename,
          imageRefs: chapter.imageRefs,
        );
      }
      throw Exception('No batches found for chapter ${chapter.chapterIndex}');
    }

    // If chapter is split across multiple batches, reconstruct it
    String translatedBody;
    if (junctions.length > 1) {
      translatedBody = await reconstructChapterContent(chapterId);
    } else {
      // Single batch for this chapter
      final junction = junctions.first;
      final batch = await repository.getBatchById(junction.batchId);

      if (batch == null || !batch.isTranslated) {
        throw Exception(
            'Batch for chapter ${chapter.chapterIndex} is not translated');
      }

      // If batch contains multiple chapters, split it
      final batchJunctions = await repository.getJunctionsForBatch(batch.id);
      if (batchJunctions.length > 1) {
        final splitContent = await splitBatchToChapters(batch.id);
        translatedBody = splitContent[chapterId] ?? '';
      } else {
        translatedBody = batch.translatedText;
      }
    }

    if (translatedBody.trim().isEmpty) {
      throw Exception(
          'No translated content for chapter ${chapter.chapterIndex}');
    }

    return ChapterExportData(
      chapterIndex: chapter.chapterIndex,
      title: chapter.title,
      translatedTitle: chapter.translatedTitle,
      translatedBody: translatedBody,
      htmlPrefix: chapter.htmlPrefix,
      htmlSuffix: chapter.htmlSuffix,
      sourceHref: chapter.sourceHref,
      originalFilename: chapter.originalFilename,
      imageRefs: chapter.imageRefs,
    );
  }
}

/// Data structure for chapter export
class ChapterExportData {
  final int chapterIndex;
  final String title;
  final String translatedTitle;
  final String translatedBody;
  final String htmlPrefix;
  final String htmlSuffix;
  final String sourceHref;
  final String? originalFilename;
  final String imageRefs;

  ChapterExportData({
    required this.chapterIndex,
    required this.title,
    required this.translatedTitle,
    required this.translatedBody,
    required this.htmlPrefix,
    required this.htmlSuffix,
    required this.sourceHref,
    this.originalFilename,
    required this.imageRefs,
  });
}
