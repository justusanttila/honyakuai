import 'dart:io';
import 'dart:convert';
import 'package:epubx/epubx.dart';
import 'package:path/path.dart' as path;
import '../../data/repositories/translation_repository.dart';
import '../../../epub/domain/services/xhtml_builder.dart';
import '../../../epub/domain/services/epub_zip_builder.dart';
import '../../../epub/domain/services/epub_parser.dart';
import '../services/batch_reconstructor.dart';
import '../services/html_processor.dart';

/// Use case for exporting translated books
class ExportTranslationUsecase {
  final TranslationRepository repository;
  late final BatchReconstructor reconstructor;

  ExportTranslationUsecase({required this.repository}) {
    reconstructor = BatchReconstructor(repository: repository);
  }

  /// Export translated book as EPUB
  Future<File> exportAsEpub({
    required String bookId,
    required String outputPath,
    required EpubBook sourceBook,
  }) async {
    // Try new schema first
    final book = await repository.getBook(bookId);
    final metadata = await repository.getBookMetadata(bookId);

    if (book == null && metadata == null) {
      throw Exception('Book not found');
    }

    // Get translated metadata if available
    final translatedMetadata = await repository.getTranslatedMetadata(bookId);
    
    // Use translated metadata if available, otherwise fall back to original
    final bookTitle = (translatedMetadata != null && translatedMetadata['title']!.isNotEmpty)
        ? translatedMetadata['title']!
        : (book?.title ?? metadata?.title ?? 'Unknown');
    final bookAuthor = (translatedMetadata != null && translatedMetadata['author']!.isNotEmpty)
        ? translatedMetadata['author']!
        : (book?.author ?? metadata?.author ?? 'Unknown');

    // Get all chapters for the book (new schema)
    final chapters = await repository.getChaptersByBook(bookId);
    if (chapters.isEmpty) {
      // Fallback to old schema
      // ignore: deprecated_member_use_from_same_package
      final oldChapters = await repository.getTranslatedChaptersForBook(bookId);
      if (oldChapters.isEmpty) {
        throw Exception('No chapters found');
      }
      // Use old export logic
      return await _exportUsingOldSchema(
        bookId: bookId,
        outputPath: outputPath,
        sourceBook: sourceBook,
        metadata: metadata!,
        oldChapters: oldChapters,
      );
    }

    // Build EPUB structure
    final epubBook = EpubBook();
    epubBook.Title = bookTitle;
    epubBook.Author = bookAuthor;

    final content = EpubContent();
    content.Html = {};
    content.Css = {};
    content.Images = {};
    content.Fonts = {};
    content.AllFiles = {};

    final pkg = EpubPackage();
    pkg.Metadata = EpubMetadata();
    pkg.Manifest = EpubManifest()..Items = [];
    pkg.Spine = EpubSpine()
      ..Items = []
      ..TableOfContents = 'ncx';
    pkg.Guide = EpubGuide()..Items = [];

    // Add CSS
    const cssHref = 'stylesheet.css';
    final cssContent = XhtmlBuilder.getDefaultCss();
    content.AllFiles![cssHref] = EpubTextContentFile()
      ..FileName = cssHref
      ..Content = cssContent
      ..ContentMimeType = 'text/css';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'css'
      ..Href = cssHref
      ..MediaType = 'text/css');

    // Add cover if exists
    final coverHref = XhtmlBuilder.findSourceCoverHref(sourceBook);
    if (coverHref != null) {
      final coverImageHref = XhtmlBuilder.extractCoverImageHref(sourceBook, coverHref);
      final coverXhtml = XhtmlBuilder.buildCoverXhtml(
        bookTitle,
        cssHref,
        coverImageHref,
      );
      content.AllFiles!['cover.xhtml'] = EpubTextContentFile()
        ..FileName = 'cover.xhtml'
        ..Content = coverXhtml
        ..ContentMimeType = 'application/xhtml+xml';
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'cover'
        ..Href = 'cover.xhtml'
        ..MediaType = 'application/xhtml+xml'
        ..Properties = 'cover');
      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = 'cover');

      // Add cover image to manifest if it exists
      if (coverImageHref != null) {
        final sourceImages = sourceBook.Content?.Images ?? {};
        final coverImage = sourceImages[coverImageHref];
        if (coverImage != null) {
          content.Images![coverImageHref] = coverImage;
          content.AllFiles![coverImageHref] = coverImage;
          String mediaType = XhtmlBuilder.guessMediaType(coverImageHref);
          pkg.Manifest!.Items!.add(EpubManifestItem()
            ..Id = 'cover_img'
            ..Href = coverImageHref
            ..MediaType = mediaType);
        }
      }
    }

    // Get all translated chapters using batch reconstructor
    final exportDataList = <ChapterExportData>[];
    final exportedBatchIds = <int>[];

    for (final chapter in chapters) {
      try {
        final exportData = await reconstructor.getChapterForExport(
          chapterId: chapter.id,
          bookId: bookId,
        );
        exportDataList.add(exportData);

        // Collect batch IDs for marking as exported
        final junctions = await repository.getJunctionsForChapter(chapter.id);
        exportedBatchIds.addAll(junctions.map((j) => j.batchId));
      } catch (e) {
        // Skip chapters that aren't fully translated
        continue;
      }
    }

    if (exportDataList.isEmpty) {
      throw Exception('No translated chapters found');
    }

    // Build navigation items
    final navItems = exportDataList.map((ch) {
      final chapterId = 'chapter_${ch.chapterIndex}';
      final chapterTitle =
          ch.translatedTitle.isNotEmpty ? ch.translatedTitle : ch.title;
      final baseName =
          '${chapterId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.xhtml';
      final href = path.posix.join('xhtml', baseName);
      return NavItem(title: chapterTitle, href: href);
    }).toList();

    // Add navigation document
    final navXhtml = XhtmlBuilder.buildNavXhtml(bookTitle, navItems);
    content.AllFiles!['nav.xhtml'] = EpubTextContentFile()
      ..FileName = 'nav.xhtml'
      ..Content = navXhtml
      ..ContentMimeType = 'application/xhtml+xml';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'nav'
      ..Href = 'nav.xhtml'
      ..MediaType = 'application/xhtml+xml'
      ..Properties = 'nav');

    // Add chapters
    for (final exportData in exportDataList) {
      final chapterId = 'chapter_${exportData.chapterIndex}';
      final baseName =
          '${chapterId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.xhtml';
      final href = path.posix.join('xhtml', baseName);

      // The translatedBody from reconstructor contains plain body content (new format)
      // or may contain full HTML structure (old format for backward compatibility)
      final displayTitle = exportData.translatedTitle.isNotEmpty
          ? exportData.translatedTitle
          : exportData.title;

      // Detect if translatedBody already has full HTML structure (old format)
      final hasHtmlStructure = _hasFullHtmlStructure(exportData.translatedBody);

      // Restore image placeholders to actual img tags before merging
      final imageRefs = jsonDecode(exportData.imageRefs) as List<dynamic>;
      final restoredTranslatedBody = EpubParser.restoreImages(
        exportData.translatedBody,
        imageRefs.cast<String>(),
        rebaseRelative: true,
      );

      // Merge translated body with original HTML structure if needed
      final mergedHtml = hasHtmlStructure 
          ? restoredTranslatedBody  // Old format - already merged, but restore images
          : HtmlProcessor.mergeTranslatedHtml(  // New format - needs merging
              htmlPrefix: exportData.htmlPrefix,
              htmlSuffix: exportData.htmlSuffix,
              translatedBody: restoredTranslatedBody,
              bookTitle: bookTitle,
              translatedChapterTitle: displayTitle,
              pageType: 'chapter',
            );

      // Normalize the XHTML structure (for old format) or wrap with XHTML (for new format)
      final chapterXhtml = XhtmlBuilder.wrapChapterXhtml(
        bookTitle,
        displayTitle,
        '../$cssHref',
        mergedHtml,
      );

      content.AllFiles![href] = EpubTextContentFile()
        ..FileName = href
        ..Content = chapterXhtml
        ..ContentMimeType = 'application/xhtml+xml';

      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = chapterId
        ..Href = href
        ..MediaType = 'application/xhtml+xml');

      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = chapterId);
    }

    // Copy images from source book
    final sourceImages = sourceBook.Content?.Images ?? {};
    for (final entry in sourceImages.entries) {
      content.Images![entry.key] = entry.value;
      content.AllFiles![entry.key] = entry.value;

      String mediaType = XhtmlBuilder.guessMediaType(entry.key);
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'img_${entry.key.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}'
        ..Href = entry.key
        ..MediaType = mediaType);
    }

    // Add NCX for compatibility
    const ncxHref = 'toc.ncx';
    final uuid = EpubZipBuilder.pseudoUuid();
    final ncxXml = XhtmlBuilder.buildNcx(
      bookTitle,
      bookAuthor,
      navItems,
      uuid,
    );
    content.AllFiles![ncxHref] = EpubTextContentFile()
      ..FileName = ncxHref
      ..Content = ncxXml
      ..ContentMimeType = 'application/x-dtbncx+xml';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'ncx'
      ..Href = ncxHref
      ..MediaType = 'application/x-dtbncx+xml');

    epubBook.Schema = EpubSchema()..Package = pkg;
    epubBook.Content = content;

    // Build ZIP
    final epubBytes = EpubZipBuilder.buildEpubZip(epubBook, content, pkg);

    // Write to file
    final file = File(outputPath);
    await file.writeAsBytes(epubBytes);

    // Mark batches as exported (deduplicate batch IDs)
    final uniqueBatchIds = exportedBatchIds.toSet().toList();
    await repository.markBatchesAsExported(uniqueBatchIds);

    return file;
  }

  /// Helper method to detect if content already has full HTML structure
  /// Returns true if content contains opening and closing HTML tags
  bool _hasFullHtmlStructure(String content) {
    return RegExp(r'<html[\s>]', caseSensitive: false).hasMatch(content) &&
        RegExp(r'</html>', caseSensitive: false).hasMatch(content);
  }

  /// Export using old schema (for backward compatibility)
  Future<File> _exportUsingOldSchema({
    required String bookId,
    required String outputPath,
    required EpubBook sourceBook,
    required dynamic metadata,
    required List<dynamic> oldChapters,
  }) async {
    final chapters = oldChapters.where((ch) => ch.isTranslated).toList();
    if (chapters.isEmpty) {
      throw Exception('No translated chapters found');
    }

    // Build EPUB structure
    final book = EpubBook();
    book.Title = metadata.title;
    book.Author = metadata.author;

    final content = EpubContent();
    content.Html = {};
    content.Css = {};
    content.Images = {};
    content.Fonts = {};
    content.AllFiles = {};

    final pkg = EpubPackage();
    pkg.Metadata = EpubMetadata();
    pkg.Manifest = EpubManifest()..Items = [];
    pkg.Spine = EpubSpine()
      ..Items = []
      ..TableOfContents = 'ncx';
    pkg.Guide = EpubGuide()..Items = [];

    // Add CSS
    const cssHref = 'stylesheet.css';
    final cssContent = XhtmlBuilder.getDefaultCss();
    content.AllFiles![cssHref] = EpubTextContentFile()
      ..FileName = cssHref
      ..Content = cssContent
      ..ContentMimeType = 'text/css';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'css'
      ..Href = cssHref
      ..MediaType = 'text/css');

    // Add cover if exists
    final coverHref = XhtmlBuilder.findSourceCoverHref(sourceBook);
    if (coverHref != null) {
      final coverImageHref = XhtmlBuilder.extractCoverImageHref(sourceBook, coverHref);
      final coverXhtml = XhtmlBuilder.buildCoverXhtml(
        metadata.title,
        cssHref,
        coverImageHref,
      );
      content.AllFiles!['cover.xhtml'] = EpubTextContentFile()
        ..FileName = 'cover.xhtml'
        ..Content = coverXhtml
        ..ContentMimeType = 'application/xhtml+xml';
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'cover'
        ..Href = 'cover.xhtml'
        ..MediaType = 'application/xhtml+xml'
        ..Properties = 'cover');
      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = 'cover');

      // Add cover image to manifest if it exists
      if (coverImageHref != null) {
        final sourceImages = sourceBook.Content?.Images ?? {};
        final coverImage = sourceImages[coverImageHref];
        if (coverImage != null) {
          content.Images![coverImageHref] = coverImage;
          content.AllFiles![coverImageHref] = coverImage;
          String mediaType = XhtmlBuilder.guessMediaType(coverImageHref);
          pkg.Manifest!.Items!.add(EpubManifestItem()
            ..Id = 'cover_img'
            ..Href = coverImageHref
            ..MediaType = mediaType);
        }
      }
    }

    // Build navigation items
    final navItems = chapters.map((ch) {
      final chapterId = 'chapter_${ch.chapterIndex}';
      final chapterTitle =
          ch.translatedTitle.isNotEmpty ? ch.translatedTitle : ch.chapterTitle;
      final baseName =
          '${chapterId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.xhtml';
      final href = path.posix.join('xhtml', baseName);
      return NavItem(title: chapterTitle, href: href);
    }).toList();

    // Add navigation document
    final navXhtml = XhtmlBuilder.buildNavXhtml(metadata.title, navItems);
    content.AllFiles!['nav.xhtml'] = EpubTextContentFile()
      ..FileName = 'nav.xhtml'
      ..Content = navXhtml
      ..ContentMimeType = 'application/xhtml+xml';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'nav'
      ..Href = 'nav.xhtml'
      ..MediaType = 'application/xhtml+xml'
      ..Properties = 'nav');

    // Add chapters
    for (final chapter in chapters) {
      final chapterId = 'chapter_${chapter.chapterIndex}';
      final baseName =
          '${chapterId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.xhtml';
      final href = path.posix.join('xhtml', baseName);

      // Restore images from stored imageRefs (JSON array)
      final imageRefsList = (jsonDecode(chapter.imageRefs) as List<dynamic>)
          .map((e) => e.toString())
          .toList();
      final restoredHtml = EpubParser.restoreImages(
        chapter.translatedContent,
        imageRefsList,
        rebaseRelative: true,
      );

      // Use translated title if available, otherwise fallback to original
      final displayTitle = chapter.translatedTitle.isNotEmpty
          ? chapter.translatedTitle
          : chapter.chapterTitle;

      // Detect if translatedContent already has full HTML structure (old format)
      final hasHtmlStructure = _hasFullHtmlStructure(restoredHtml);

      // Merge translated body with original HTML structure if needed
      final mergedHtml = hasHtmlStructure 
          ? restoredHtml  // Old format - already merged
          : HtmlProcessor.mergeTranslatedHtml(  // New format - needs merging
              htmlPrefix: chapter.htmlPrefix,
              htmlSuffix: chapter.htmlSuffix,
              translatedBody: restoredHtml,
              bookTitle: metadata.title,
              translatedChapterTitle: displayTitle,
              pageType: 'chapter',
            );

      final chapterXhtml = XhtmlBuilder.wrapChapterXhtml(
        metadata.title,
        displayTitle,
        '../$cssHref',
        mergedHtml,
      );

      content.AllFiles![href] = EpubTextContentFile()
        ..FileName = href
        ..Content = chapterXhtml
        ..ContentMimeType = 'application/xhtml+xml';

      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = chapterId
        ..Href = href
        ..MediaType = 'application/xhtml+xml');

      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = chapterId);
    }

    // Copy images from source book
    final sourceImages = sourceBook.Content?.Images ?? {};
    for (final entry in sourceImages.entries) {
      content.Images![entry.key] = entry.value;
      content.AllFiles![entry.key] = entry.value;

      String mediaType = XhtmlBuilder.guessMediaType(entry.key);
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'img_${entry.key.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}'
        ..Href = entry.key
        ..MediaType = mediaType);
    }

    // Add NCX for compatibility
    const ncxHref = 'toc.ncx';
    final uuid = EpubZipBuilder.pseudoUuid();
    final ncxXml = XhtmlBuilder.buildNcx(
      metadata.title,
      metadata.author ?? 'Unknown Author',
      navItems,
      uuid,
    );
    content.AllFiles![ncxHref] = EpubTextContentFile()
      ..FileName = ncxHref
      ..Content = ncxXml
      ..ContentMimeType = 'application/x-dtbncx+xml';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'ncx'
      ..Href = ncxHref
      ..MediaType = 'application/x-dtbncx+xml');

    book.Schema = EpubSchema()..Package = pkg;
    book.Content = content;

    // Build ZIP
    final epubBytes = EpubZipBuilder.buildEpubZip(book, content, pkg);

    // Write to file
    final file = File(outputPath);
    await file.writeAsBytes(epubBytes);

    // Mark chapters as exported (old schema)
    final chapterIndices =
        chapters.map((ch) => ch.chapterIndex).cast<int>().toList();
    // ignore: deprecated_member_use_from_same_package
    await repository.markChaptersAsExported(bookId, chapterIndices);

    return file;
  }

  /// Export as plain text
  Future<File> exportAsText({
    required String bookId,
    required String outputPath,
  }) async {
    // Try new schema first
    final book = await repository.getBook(bookId);
    final metadata = await repository.getBookMetadata(bookId);

    if (book == null && metadata == null) {
      throw Exception('Book not found');
    }

    final bookTitle = book?.title ?? metadata?.title ?? 'Unknown';
    final bookAuthor = book?.author ?? metadata?.author ?? 'Unknown';

    final buffer = StringBuffer()
      ..writeln(bookTitle)
      ..writeln('by $bookAuthor')
      ..writeln('');

    // Get all chapters for the book (new schema)
    final chapters = await repository.getChaptersByBook(bookId);
    if (chapters.isNotEmpty) {
      // Use new schema
      final exportedBatchIds = <int>[];

      for (final chapter in chapters) {
        try {
          final exportData = await reconstructor.getChapterForExport(
            chapterId: chapter.id,
            bookId: bookId,
          );

          buffer
            ..writeln('=== ${exportData.title} ===')
            ..writeln(XhtmlBuilder.stripHtml(exportData.translatedBody))
            ..writeln('');

          // Collect batch IDs for marking as exported
          final junctions = await repository.getJunctionsForChapter(chapter.id);
          exportedBatchIds.addAll(junctions.map((j) => j.batchId));
        } catch (e) {
          // Skip chapters that aren't fully translated
          continue;
        }
      }

      final file = File(outputPath);
      await file.writeAsString(buffer.toString());

      // Mark batches as exported
      final uniqueBatchIds = exportedBatchIds.toSet().toList();
      await repository.markBatchesAsExported(uniqueBatchIds);

      return file;
    }

    // Fallback to old schema
    // ignore: deprecated_member_use_from_same_package
    final allChapters = await repository.getTranslatedChaptersForBook(bookId);
    final translatedChapters =
        allChapters.where((ch) => ch.isTranslated).toList();

    if (translatedChapters.isEmpty) {
      throw Exception('No translated chapters found');
    }

    for (final chapter in translatedChapters) {
      buffer
        ..writeln('=== ${chapter.chapterTitle} ===')
        ..writeln(XhtmlBuilder.stripHtml(chapter.translatedContent))
        ..writeln('');
    }

    final file = File(outputPath);
    await file.writeAsString(buffer.toString());

    // Mark chapters as exported (old schema)
    final chapterIndices =
        translatedChapters.map((ch) => ch.chapterIndex).toList();
    // ignore: deprecated_member_use_from_same_package
    await repository.markChaptersAsExported(bookId, chapterIndices);

    return file;
  }
}
