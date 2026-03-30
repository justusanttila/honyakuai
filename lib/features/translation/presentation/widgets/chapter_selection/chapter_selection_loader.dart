import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:epubx/epubx.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../services/app_logger.dart';
import '../../../../../core/providers/translation_providers.dart';
import '../../../../epub/domain/services/epub_batch_builder.dart';
import '../../../../input/domain/input_style_registry.dart';
import '../../../../translation/data/models/translatable_chapter.dart';
import '../../../../translation/data/models/translation_batch.dart';

class ChapterSelectionLoadResult {
  final List<TranslationBatch> batches;
  final String? errorMessage;

  const ChapterSelectionLoadResult({
    required this.batches,
    this.errorMessage,
  });
}

Future<ChapterSelectionLoadResult> loadChapterSelectionBatches({
  required WidgetRef ref,
  required String epubPath,
  required String bookId,
}) async {
  final orchestrator = ref.read(translationOrchestratorProvider);
  if (orchestrator == null) {
    return const ChapterSelectionLoadResult(
      batches: [],
      errorMessage: 'No AI model selected',
    );
  }

  try {
    return await _loadBatchesOnce(
      ref: ref,
      epubPath: epubPath,
      bookId: bookId,
    );
  } catch (e) {
    AppLogger().e('Error loading batches: $e');

    if (_isRecoverableDatabaseError(e)) {
      AppLogger().i(
        'Database connection issue detected, retrying on same instance',
      );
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
      text.contains('database connection') ||
      text.contains('Bad state');
}

Future<ChapterSelectionLoadResult> _loadBatchesOnce({
  required WidgetRef ref,
  required String epubPath,
  required String bookId,
}) async {
  final orchestrator = ref.read(translationOrchestratorProvider)!;

  final existingBook = await orchestrator.translationRepository.getBook(bookId);
  final existingChapters = existingBook != null
      ? await orchestrator.translationRepository.getChaptersByBook(bookId)
      : <dynamic>[];

  if (existingChapters.isNotEmpty) {
    final existingBatches =
        await orchestrator.translationRepository.getBatchesForBook(bookId);

    final allChapters =
        await orchestrator.translationRepository.getChaptersByBook(bookId);
    final chapterTranslatedTitles = <int, String>{};
    for (final chapter in allChapters) {
      if (chapter.translatedTitle.isNotEmpty) {
        chapterTranslatedTitles[chapter.chapterIndex] = chapter.translatedTitle;
      }
    }

    if (existingBatches.isNotEmpty) {
      final createdBatches = <TranslationBatch>[];
      for (final dbBatch in existingBatches) {
        final dbChapters =
            await orchestrator.translationRepository.getTranslatedChaptersForBatch(
          dbBatch.id,
        );

        final modelChapters = dbChapters.map((dbChapter) {
          List<String> imageRefs = [];
          try {
            imageRefs = List<String>.from(jsonDecode(dbChapter.imageRefs));
          } catch (e) {
            AppLogger().w(
              'Failed to parse imageRefs for chapter ${dbChapter.chapterIndex}: $e',
            );
          }

          final translatedTitle =
              chapterTranslatedTitles[dbChapter.chapterIndex];
          final title =
              (translatedTitle != null && translatedTitle.isNotEmpty)
                  ? translatedTitle
                  : dbChapter.title;

          return TranslatableChapter(
            id: 'chapter_${dbChapter.chapterIndex}',
            title: title,
            htmlContent: '',
            htmlPrefix: dbChapter.htmlPrefix,
            htmlSuffix: dbChapter.htmlSuffix,
            imageRefs: imageRefs,
            originalFilename: dbChapter.originalFilename,
            pageType: 'chapter',
            sourceHref: dbChapter.sourceHref,
          );
        }).toList();

        createdBatches.add(
          TranslationBatch(
            id: dbBatch.batchIndex,
            label: 'Batch ${dbBatch.batchIndex}',
            pageIds: modelChapters.map((ch) => ch.id).toList(),
            chapters: modelChapters,
            pageCount: modelChapters.length,
            approxContentLength: dbBatch.originalText.length,
            batchType: dbBatch.batchType,
          ),
        );
      }

      if (createdBatches.every((batch) => batch.chapters.isEmpty)) {
        AppLogger().w(
          'No chapters loaded from database for existing batches, falling back to input extraction',
        );
      } else {
        return ChapterSelectionLoadResult(batches: createdBatches);
      }
    } else {
      final dbChapters =
          await orchestrator.translationRepository.getChaptersByBook(bookId);
      if (dbChapters.isNotEmpty) {
        final translatableChapters = dbChapters.map((dbChapter) {
          List<String> imageRefs = [];
          try {
            imageRefs = List<String>.from(jsonDecode(dbChapter.imageRefs));
          } catch (e) {
            AppLogger().w(
              'Failed to parse imageRefs for chapter ${dbChapter.chapterIndex}: $e',
            );
          }

          final translatedTitle = chapterTranslatedTitles[dbChapter.chapterIndex];
          final title =
              (translatedTitle != null && translatedTitle.isNotEmpty)
                  ? translatedTitle
                  : dbChapter.title;

          return TranslatableChapter(
            id: 'chapter_${dbChapter.chapterIndex}',
            title: title,
            htmlContent: '',
            htmlPrefix: dbChapter.htmlPrefix,
            htmlSuffix: dbChapter.htmlSuffix,
            imageRefs: imageRefs,
            originalFilename: dbChapter.originalFilename,
            pageType: 'chapter',
            sourceHref: dbChapter.sourceHref,
          );
        }).toList();

        final createdBatches = <TranslationBatch>[];
        if (translatableChapters.isNotEmpty) {
          createdBatches.add(
            TranslationBatch(
              id: 0,
              label: 'All Chapters',
              pageIds: translatableChapters.map((ch) => ch.id).toList(),
              chapters: translatableChapters,
              pageCount: translatableChapters.length,
              approxContentLength: translatableChapters.fold<int>(
                0,
                (sum, ch) => sum + ch.htmlContent.length,
              ),
              batchType: 'content',
            ),
          );
        }
        return ChapterSelectionLoadResult(batches: createdBatches);
      }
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

  final parseResult = await parser.parse(epubPath).timeout(
    const Duration(seconds: 30),
    onTimeout: () => throw TimeoutException('File parsing timed out'),
  );

  final extractedChapters = parseResult.chapters;
  final metadata = <String, String>{
    'title': parseResult.title,
    'author': 'Unknown',
  };

  if (parser.id == 'epub') {
    final bytes = await file.readAsBytes();
    final sourceBook = await EpubReader.readBook(bytes);
    final epubMetadata = orchestrator.extractMetadata(sourceBook);
    metadata.addAll(epubMetadata);
  }

  final chapterIdMap = await orchestrator.saveChaptersToDatabase(
    bookId: bookId,
    chapters: extractedChapters,
    bookMetadata: metadata,
  );

  final batchBuilder = EpubBatchBuilder();
  final createdBatches = await batchBuilder.buildTranslationBatches(
    allPages: extractedChapters,
    bookTitle: metadata['title'] ?? 'Unknown',
    bookAuthor: metadata['author'] ?? 'Unknown',
    oneChapterPerContentBatch: parser.id == 'syosetu_html',
  );

  await orchestrator.saveBatchesToDatabase(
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
