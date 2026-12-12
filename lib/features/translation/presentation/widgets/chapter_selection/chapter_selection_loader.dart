import 'dart:async';
import 'dart:convert';

import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/app_logger.dart';
import '../../../../../core/database/daos/chapter_batch_junction_dao.dart';
import '../../../../../core/providers/settings_provider.dart';
import '../../../../../core/providers/translation_providers.dart';
import '../../../../books/domain/book_structure.dart';
import '../../../domain/session/translation_context_settings.dart';
import '../../../../translation/data/models/translatable_chapter.dart';
import '../../../../translation/data/models/translation_batch.dart';

/// Turns [ChapterBatchJunctionDao.getBatchOutline] rows into the batches
/// the chapter list shows. A chapter shows its translated title when it
/// has one.
List<TranslationBatch> batchesFromOutline(List<BatchOutlineRow> outline) {
  final batches = <TranslationBatch>[];
  var i = 0;
  while (i < outline.length) {
    final first = outline[i];
    final chapters = <TranslatableChapter>[];
    while (i < outline.length && outline[i].batchId == first.batchId) {
      final row = outline[i++];
      final chapterIndex = row.chapterIndex;
      if (chapterIndex == null) continue;
      var imageRefs = const <String>[];
      try {
        imageRefs = List<String>.from(jsonDecode(row.imageRefs));
      } catch (e) {
        AppLogger().w(
          'Failed to parse imageRefs for chapter $chapterIndex: $e',
        );
      }
      chapters.add(
        TranslatableChapter(
          id: 'chapter_$chapterIndex',
          title: row.translatedTitle.isNotEmpty
              ? row.translatedTitle
              : row.title,
          htmlContent: '',
          htmlPrefix: row.htmlPrefix,
          htmlSuffix: row.htmlSuffix,
          imageRefs: imageRefs,
          originalFilename: row.originalFilename,
          pageType: 'chapter',
          sourceHref: row.sourceHref,
        ),
      );
    }
    batches.add(
      TranslationBatch(
        id: first.batchIndex,
        label: 'Batch ${first.batchIndex}',
        pageIds: [for (final c in chapters) c.id],
        chapters: chapters,
        pageCount: chapters.length,
        approxContentLength: first.originalLength,
        batchType: first.batchType,
      ),
    );
  }
  return batches;
}

class ChapterSelectionLoadResult {
  final List<TranslationBatch> batches;
  final String? errorMessage;

  const ChapterSelectionLoadResult({required this.batches, this.errorMessage});
}

Future<ChapterSelectionLoadResult> loadChapterSelectionBatches({
  required WidgetRef ref,
  required String epubPath,
  required String bookId,
}) async {
  try {
    return await _loadBatchesOnce(ref: ref, epubPath: epubPath, bookId: bookId);
  } catch (e) {
    AppLogger().e('Error loading batches: $e');

    if (_isRecoverableDatabaseError(e)) {
      AppLogger().i('Database connection issue detected, retrying after delay');
      await Future.delayed(const Duration(milliseconds: 100));
      try {
        return await _loadBatchesOnce(
          ref: ref,
          epubPath: epubPath,
          bookId: bookId,
        );
      } catch (retryError) {
        AppLogger().e('Retry also failed: $retryError');
        return ChapterSelectionLoadResult(
          batches: _fallbackBatches(),
          errorMessage: retryError.toString(),
        );
      }
    }

    return ChapterSelectionLoadResult(
      batches: _fallbackBatches(),
      errorMessage: e.toString(),
    );
  }
}

bool _isRecoverableDatabaseError(Object error) {
  final text = error.toString();
  return text.contains('Can\'t re-open a database after closing it') ||
      text.contains('database connection');
}

Future<ChapterSelectionLoadResult> _loadBatchesOnce({
  required WidgetRef ref,
  required String epubPath,
  required String bookId,
}) async {
  final repository = ref.read(translationRepositoryProvider);
  final junctions = repository.db.chapterBatchJunctionDao;

  // A stored book is read from one light query: the list needs titles and
  // sizes, not the text of every batch.
  if (await junctions.bookHasChapters(bookId)) {
    // What is still to be translated follows the Max batch size setting.
    // That can take seconds for a long novel, so the list shows the stored
    // batches meanwhile and loads again when anything changed.
    unawaited(
      ref.read(translationStateProvider.notifier).resplitUntranslated(bookId),
    );
    final outline = await junctions.getBatchOutline(bookId);
    if (outline.isNotEmpty) {
      final createdBatches = batchesFromOutline(outline);
      if (createdBatches.every((batch) => batch.chapters.isEmpty)) {
        AppLogger().w(
          'No chapters loaded from database for existing batches, falling back to input extraction',
        );
      } else {
        return ChapterSelectionLoadResult(batches: createdBatches);
      }
    } else {
      AppLogger().i(
        'Chapters exist but no batch structure found in DB; rebuilding from source file',
      );
    }
  }

  // A book never opened: read its file once and keep what it holds.
  final createdBatches = await ref
      .read(bookStructureProvider)
      .storeFromFile(
        bookId: bookId,
        path: epubPath,
        measure: await batchMeasureForBook(
          repository.db,
          bookId,
          settings: ref.read(translationContextSettingsProvider),
          targetLanguage: ref.read(targetLanguageProvider),
        ),
      );

  return ChapterSelectionLoadResult(batches: createdBatches);
}

List<TranslationBatch> _fallbackBatches() {
  return [
    TranslationBatch(
      id: 0,
      label: 'Full Content',
      pageIds: const ['fallback'],
      chapters: const [],
      pageCount: 1,
      approxContentLength: 1000,
      batchType: 'content',
    ),
  ];
}
