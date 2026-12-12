import 'dart:io';
import 'dart:isolate';

import 'package:epubx/epubx.dart';

import '../../../translation/data/models/translatable_chapter.dart';
import '../../../translation/data/models/translation_batch.dart';
import '../../../translation/domain/session/batch_sizing.dart';
import 'epub_batch_builder.dart';
import 'epub_parser.dart';

class EpubPreprocessResult {
  final Map<String, String> metadata;
  final List<TranslatableChapter> chapters;
  final List<TranslationBatch> batches;

  const EpubPreprocessResult({
    required this.metadata,
    required this.chapters,
    required this.batches,
  });
}

Future<EpubPreprocessResult> preprocessEpubInIsolate({
  required String epubPath,
  bool oneChapterPerContentBatch = false,
  BatchMeasure? measure,
}) async {
  final payload = await Isolate.run(
    () => _buildEpubPreprocessPayload(
      epubPath,
      oneChapterPerContentBatch,
      measure,
    ),
  );

  return _decodeEpubPreprocessPayload(payload);
}

Future<Map<String, dynamic>> _buildEpubPreprocessPayload(
  String epubPath,
  bool oneChapterPerContentBatch,
  BatchMeasure? measure,
) async {
  final bytes = await File(epubPath).readAsBytes();
  final book = await EpubReader.readBook(bytes);
  final parser = EpubParser(book: book);

  final title = book.Title ?? 'Unknown Title';
  final author = book.Author ?? 'Unknown Author';

  final chapters = await parser.extractChapters();
  final batches = await EpubBatchBuilder().buildTranslationBatches(
    allPages: chapters,
    bookTitle: title,
    bookAuthor: author,
    oneChapterPerContentBatch: oneChapterPerContentBatch,
    measure: measure,
  );

  final chaptersPayload = chapters.map(_chapterToPayload).toList();
  final batchesPayload = batches.map(_batchToPayload).toList();

  return {
    'metadata': {'title': title, 'author': author},
    'chapters': chaptersPayload,
    'batches': batchesPayload,
  };
}

Map<String, dynamic> _chapterToPayload(TranslatableChapter chapter) {
  return {
    'id': chapter.id,
    'title': chapter.title,
    'htmlContent': chapter.htmlContent,
    'htmlPrefix': chapter.htmlPrefix,
    'htmlSuffix': chapter.htmlSuffix,
    'imageRefs': chapter.imageRefs,
    'originalFilename': chapter.originalFilename,
    'pageType': chapter.pageType,
    'sourceHref': chapter.sourceHref,
  };
}

Map<String, dynamic> _batchToPayload(TranslationBatch batch) {
  return {
    'id': batch.id,
    'label': batch.label,
    'pageIds': batch.pageIds,
    'chapterIds': batch.chapters.map((ch) => ch.id).toList(),
    'pageCount': batch.pageCount,
    'approxContentLength': batch.approxContentLength,
    'batchType': batch.batchType,
    'batchIndex': batch.batchIndex,
    'dbId': batch.dbId,
  };
}

EpubPreprocessResult _decodeEpubPreprocessPayload(Map<String, dynamic> payload) {
  final metadataRaw = payload['metadata'] as Map<dynamic, dynamic>? ?? const {};
  final metadata = <String, String>{
    'title': (metadataRaw['title'] ?? 'Unknown Title').toString(),
    'author': (metadataRaw['author'] ?? 'Unknown Author').toString(),
  };

  final chapterPayloadList = (payload['chapters'] as List<dynamic>? ?? const []);
  final chapters = chapterPayloadList
      .whereType<Map<dynamic, dynamic>>()
      .map(_chapterFromPayload)
      .toList();

  final chapterById = {for (final chapter in chapters) chapter.id: chapter};
  final batchPayloadList = (payload['batches'] as List<dynamic>? ?? const []);
  final batches = batchPayloadList
      .whereType<Map<dynamic, dynamic>>()
      .map((raw) => _batchFromPayload(raw, chapterById))
      .toList();

  return EpubPreprocessResult(
    metadata: metadata,
    chapters: chapters,
    batches: batches,
  );
}

TranslatableChapter _chapterFromPayload(Map<dynamic, dynamic> raw) {
  final imageRefsRaw = raw['imageRefs'] as List<dynamic>? ?? const [];

  return TranslatableChapter(
    id: (raw['id'] ?? '').toString(),
    title: (raw['title'] ?? '').toString(),
    htmlContent: (raw['htmlContent'] ?? '').toString(),
    htmlPrefix: (raw['htmlPrefix'] ?? '').toString(),
    htmlSuffix: (raw['htmlSuffix'] ?? '').toString(),
    imageRefs: imageRefsRaw.map((e) => e.toString()).toList(),
    originalFilename: raw['originalFilename']?.toString(),
    pageType: (raw['pageType'] ?? 'chapter').toString(),
    sourceHref: (raw['sourceHref'] ?? '').toString(),
  );
}

TranslationBatch _batchFromPayload(
  Map<dynamic, dynamic> raw,
  Map<String, TranslatableChapter> chapterById,
) {
  final pageIdsRaw = raw['pageIds'] as List<dynamic>? ?? const [];
  final chapterIdsRaw = raw['chapterIds'] as List<dynamic>? ?? const [];

  final pageIds = pageIdsRaw.map((e) => e.toString()).toList();
  final chapters = chapterIdsRaw
      .map((id) => chapterById[id.toString()])
      .whereType<TranslatableChapter>()
      .toList();

  final id = int.tryParse((raw['id'] ?? '0').toString()) ?? 0;
  final pageCount = int.tryParse((raw['pageCount'] ?? '${chapters.length}').toString()) ?? chapters.length;
  final approxContentLength = int.tryParse((raw['approxContentLength'] ?? '0').toString()) ?? 0;
  final batchIndexRaw = raw['batchIndex'];
  final dbIdRaw = raw['dbId'];

  return TranslationBatch(
    id: id,
    label: (raw['label'] ?? 'Batch $id').toString(),
    pageIds: pageIds,
    chapters: chapters,
    pageCount: pageCount,
    approxContentLength: approxContentLength,
    batchType: (raw['batchType'] ?? 'content').toString(),
    batchIndex: batchIndexRaw == null ? null : int.tryParse(batchIndexRaw.toString()),
    dbId: dbIdRaw == null ? null : int.tryParse(dbIdRaw.toString()),
  );
}
