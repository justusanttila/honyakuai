import 'package:epubx/epubx.dart';
import '../features/epub/domain/services/epub_parser.dart';
import '../features/epub/domain/services/epub_batch_builder.dart';
import '../features/translation/data/models/translatable_chapter.dart';
import '../features/translation/data/models/translation_batch.dart';

/// Refactored EPUB pipeline that coordinates parsing and batch building
class EpubPipelineRefactored {
  final EpubBook book;
  late final EpubParser parser;
  late final EpubBatchBuilder batchBuilder;

  EpubPipelineRefactored({required this.book}) {
    parser = EpubParser(book: book);
    batchBuilder = EpubBatchBuilder();
  }

  /// Extract chapters from EPUB in spine order
  Future<List<TranslatableChapter>> extractChapters() async {
    return await parser.extractChapters();
  }

  /// Extract front matter pages (TOC, copyright, etc.)
  Future<List<TranslatableChapter>> extractFrontMatter() async {
    return await parser.extractFrontMatter();
  }

  /// Build translation batches based on token/character count
  /// Groups all pages (front matter + chapters) into batches for API calls
  Future<List<TranslationBatch>> buildTranslationBatches({
    int maxBatchSizeBytes = 15000,
  }) async {
    final frontMatter = await extractFrontMatter();
    final chapters = await extractChapters();
    final allPages = [...frontMatter, ...chapters];

    return await batchBuilder.buildTranslationBatches(
      allPages: allPages,
      maxBatchSizeBytes: maxBatchSizeBytes,
    );
  }

  /// Restore image placeholders to actual img tags
  static String restoreImages(
    String htmlContent,
    List<String> imageRefs, {
    bool rebaseRelative = false,
  }) {
    return EpubParser.restoreImages(
      htmlContent,
      imageRefs,
      rebaseRelative: rebaseRelative,
    );
  }
}
