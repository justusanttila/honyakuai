import 'dart:convert';

import '../../../../core/database/app_database.dart' show Chapter;
import '../../../../services/app_logger.dart';
import '../../data/models/translatable_chapter.dart';
import '../../data/models/translation_batch.dart';
import '../../data/repositories/translation_repository.dart';

/// Reads a stored book's chapters and batches the way a run uses them:
/// the database is the one source of truth, also right after a new book
/// was parsed and saved.
class RunBatchLoader {
  RunBatchLoader(this.repository);

  final TranslationRepository repository;

  /// Book [bookId]'s chapters, without their text (the batches hold it).
  Future<List<TranslatableChapter>> chapters(String bookId) async {
    final rows = await repository.getChaptersByBook(bookId);
    return [for (final row in rows) chapterOf(row)];
  }

  /// Book [bookId]'s batches in order, each with those of [chapters] the
  /// database puts in it.
  Future<List<TranslationBatch>> batches(
    String bookId,
    List<TranslatableChapter> chapters,
  ) async {
    final stored = await repository.getBatchesForBook(bookId);
    final byIndex = <int, TranslatableChapter>{
      for (final chapter in chapters)
        if (_chapterIndex(chapter.id) case final index?) index: chapter,
    };
    final result = <TranslationBatch>[];
    for (final batch in stored) {
      final inBatch = <TranslatableChapter>[];
      for (final row in await repository.getChaptersForBatch(batch.id)) {
        final chapter = byIndex[row.chapterIndex];
        if (chapter != null) {
          inBatch.add(chapter);
        } else {
          AppLogger().w(
            'Batch ${batch.batchIndex} of $bookId names chapter '
            '${row.chapterIndex}, which the book does not have',
          );
        }
      }
      result.add(
        TranslationBatch(
          id: batch.batchIndex,
          label: 'Batch ${batch.batchIndex + 1}',
          pageIds: [for (final c in inBatch) c.id],
          chapters: inBatch,
          pageCount: inBatch.length,
          approxContentLength: inBatch.fold<int>(
            0,
            (sum, c) => sum + c.htmlContent.length,
          ),
          batchType: batch.batchType,
          batchIndex: batch.batchIndex,
          dbId: batch.id,
        ),
      );
    }
    return result;
  }

  /// The run's view of a stored chapter. A chapter whose image list can't
  /// be read is translated without its images.
  static TranslatableChapter chapterOf(Chapter row) {
    var imageRefs = <String>[];
    try {
      imageRefs = List<String>.from(jsonDecode(row.imageRefs) as List);
    } catch (e) {
      AppLogger().w('Failed to parse imageRefs for chapter ${row.id}: $e');
    }
    return TranslatableChapter(
      id: 'chapter_${row.chapterIndex}',
      title: row.title,
      htmlContent: '',
      htmlPrefix: row.htmlPrefix,
      htmlSuffix: row.htmlSuffix,
      imageRefs: imageRefs,
      originalFilename: row.originalFilename,
      pageType: 'chapter',
      sourceHref: row.sourceHref,
    );
  }

  /// The chapter number in a chapter id ("chapter_5" or "ch_5").
  static int? _chapterIndex(String chapterId) {
    final match = RegExp(r'(?:ch_|chapter_)(\d+)').firstMatch(chapterId);
    return match == null ? null : int.tryParse(match.group(1) ?? '');
  }
}
