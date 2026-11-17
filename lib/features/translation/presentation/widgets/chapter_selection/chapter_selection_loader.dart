import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:epubx/epubx.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/app_logger.dart';
import '../../../../../core/database/daos/chapter_batch_junction_dao.dart';
import '../../../../../core/providers/translation_providers.dart';
import '../../../../epub/domain/services/epub_batch_builder.dart';
import '../../../domain/session/batch_sizing.dart';
import '../../../domain/session/translation_context_settings.dart';
import '../../../../input/domain/input_style_registry.dart';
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

  final file = File(epubPath);
  if (!await file.exists()) {
    throw Exception(
      'Input file not found: $epubPath. Please ensure the file exists or load a different book.',
    );
  }

  final parser = InputStyleRegistry.findForFile(epubPath);
  if (parser == null) {
    throw Exception(
      'Unsupported file format: $epubPath. Please select a supported input format.',
    );
  }

  final parseResult = await parser
      .parse(epubPath)
      .timeout(
        const Duration(seconds: 30),
        onTimeout: () => throw TimeoutException('File parsing timed out'),
      );

  final extractedChapters = parseResult.chapters;
  final metadata = <String, String>{
    'title': parseResult.title,
    'author': parseResult.author,
  };

  if (parser.id == 'epub') {
    final bytes = await file.readAsBytes();
    final sourceBook = await EpubReader.readBook(bytes);
    final epubMetadata = <String, String>{
      'title': sourceBook.Title ?? 'Unknown Title',
      'author': sourceBook.Author ?? 'Unknown Author',
    };
    metadata.addAll(epubMetadata);
  }

  final batchBuilder = EpubBatchBuilder();
  final createdBatches = await batchBuilder.buildTranslationBatches(
    allPages: extractedChapters,
    bookTitle: metadata['title'] ?? 'Unknown',
    bookAuthor: metadata['author'] ?? 'Unknown',
    oneChapterPerContentBatch: parser.id == 'syosetu_html',
    maxBatchSizeBytes: BatchSizing.batchChars(
      ref.read(translationContextSettingsProvider).contextLength,
    ),
  );

  // Persist parsed structure at import/load time so chapter selection and
  // later translation runs share a single DB-backed structure.
  final chapterIdMap = await repository.saveChaptersBulk(
    bookId: bookId,
    chapters: extractedChapters,
    bookMetadata: metadata,
  );
  await repository.saveBatchesBulk(
    bookId: bookId,
    batches: createdBatches,
    chapterIdMap: chapterIdMap,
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
