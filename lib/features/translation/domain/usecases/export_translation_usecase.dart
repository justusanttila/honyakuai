import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:epubx/epubx.dart';
import 'package:path/path.dart' as path;
import '../../../books/data/book_image_store.dart';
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

  /// Export translated book as EPUB.
  ///
  /// [sourceBook] is optional.  When present (EPUB source) the original cover
  /// page and any embedded images are copied into the output.  When `null`
  /// (e.g. Syosetu HTML source) the output is built entirely from scratch.
  ///
  /// [cover] is the book's cover. When it is one of the source EPUB's own
  /// pictures, the file's cover page stays and the picture is marked as the
  /// cover; otherwise the book opens with a cover page showing it.
  Future<File> exportAsEpub({
    required String bookId,
    required String outputPath,
    EpubBook? sourceBook,
    Map<String, Uint8List> images = const {},
    Map<String, StoredPicture> webImages = const {},
    BookCoverPicture? cover,
  }) async {
    final book = await repository.getBook(bookId);
    if (book == null) {
      throw Exception('Book not found');
    }

    final translatedTitle = (book.translatedTitle ?? '').trim();
    final translatedAuthor = (book.translatedAuthor ?? '').trim();
    final bookTitle = translatedTitle.isNotEmpty ? translatedTitle : book.title;
    final bookAuthor = translatedAuthor.isNotEmpty
        ? translatedAuthor
        : (book.author ?? 'Unknown');

    // Load all chapters so partially translated chapters can still be exported
    // with the translated parts that are currently available.
    final chapters = await repository.getChaptersByBook(bookId);
    if (chapters.isEmpty) {
      throw Exception('No chapters found');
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
    const cssHref = 'style/book.css';
    final cssContent = await XhtmlBuilder.getDefaultCss();
    content.AllFiles![cssHref] = EpubTextContentFile()
      ..FileName = cssHref
      ..Content = cssContent
      ..ContentMimeType = 'text/css';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'css'
      ..Href = cssHref
      ..MediaType = 'text/css');

    // The cover picture's place in the book, and whether the book gets a
    // cover page of its own (rather than the source EPUB's).
    String? coverImageHref;
    StoredPicture? addedCover;
    var ownCoverPage = false;
    if (cover != null) {
      final sourceImageKeys = sourceBook?.Content?.Images?.keys ?? const [];
      final inSource = BookImageStore.isWebRef(cover.path) ||
              BookImageStore.isPickedCover(cover.path)
          ? null
          : BookImageStore.matchPath(sourceImageKeys, cover.path, (k) => k);
      final web = webImages[cover.path];
      if (inSource != null) {
        coverImageHref = inSource;
      } else if (web != null) {
        coverImageHref = webImagePath(web);
        ownCoverPage = true;
      } else if (sourceBook == null && images.containsKey(cover.path)) {
        coverImageHref = cover.path;
        ownCoverPage = true;
      } else {
        addedCover = cover.picture;
        coverImageHref =
            'Images/cover${BookImageStore.extensionOf(cover.picture.mediaType)}';
        ownCoverPage = true;
      }
    }
    if (ownCoverPage) {
      const coverPageHref = 'cover.xhtml';
      content.AllFiles![coverPageHref] = EpubTextContentFile()
        ..FileName = coverPageHref
        ..Content = XhtmlBuilder.buildCoverXhtml(
          bookTitle,
          cssHref,
          coverImageHref,
        )
        ..ContentMimeType = 'application/xhtml+xml';
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'cover_page'
        ..Href = coverPageHref
        ..MediaType = 'application/xhtml+xml');
      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = 'cover_page');
      pkg.Guide!.Items!.add(EpubGuideReference()
        ..Href = coverPageHref
        ..Title = 'Cover'
        ..Type = 'cover');
    }

    // For EPUB source: copy original front matter and cover pages verbatim
    // (copyright page, title page, original TOC, etc.) in spine order.
    if (sourceBook != null) {
      final parser = EpubParser(book: sourceBook);
      final frontMatterHrefs = parser.findFrontMatterHrefs();
      final coverHref = parser.findCoverHref();
      if (coverHref != null) frontMatterHrefs.add(coverHref);
      // A cover chosen in the app replaces the file's cover page.
      if (ownCoverPage && coverHref != null) {
        frontMatterHrefs.remove(coverHref);
      }

      final srcManifest =
          sourceBook.Schema?.Package?.Manifest?.Items ?? [];
      final srcSpine = sourceBook.Schema?.Package?.Spine?.Items ?? [];
      final idToHref = <String, String>{
        for (final item in srcManifest)
          if (item.Id != null && item.Href != null) item.Id!: item.Href!
      };
      final srcHtmlFiles = sourceBook.Content?.Html ?? {};

      for (final spineItem in srcSpine) {
        final href =
            spineItem.IdRef != null ? idToHref[spineItem.IdRef!] : null;
        if (href == null || !frontMatterHrefs.contains(href)) continue;

        final file = srcHtmlFiles[href];
        if (file == null || (file.Content?.isEmpty ?? true)) continue;

        final cssRel = XhtmlBuilder.relativeCssHref(href, cssHref);
        final normalizedContent =
            XhtmlBuilder.normalizeCss(file.Content!, cssRel);
        final safeId =
            'fm_${href.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';

        content.AllFiles![href] = EpubTextContentFile()
          ..FileName = href
          ..Content = normalizedContent
          ..ContentMimeType = 'application/xhtml+xml';
        pkg.Manifest!.Items!.add(EpubManifestItem()
          ..Id = safeId
          ..Href = href
          ..MediaType = 'application/xhtml+xml');
        pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = safeId);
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
        // Skip chapters with no translated content yet.
        continue;
      }
    }

    if (exportDataList.isEmpty) {
      throw Exception('No translated chapters found');
    }

    // Build navigation items
    final navItems = exportDataList.map((ch) {
      final chapterId = _getChapterId(ch);
      final chapterTitle =
          ch.translatedTitle.isNotEmpty ? ch.translatedTitle : ch.title;
      final baseName =
          '${chapterId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.xhtml';
      final href = path.posix.join('xhtml', baseName);
      return NavItem(title: chapterTitle, href: href);
    }).toList();

    // Add generated title page and visible TOC — Syosetu only (no source EPUB)
    if (sourceBook == null) {
      final subtitle = _buildChapterRangeSubtitle(navItems);
      final titlePageXhtml = XhtmlBuilder.buildTitlePageXhtml(
        bookTitle,
        subtitle,
        cssHref,
        'toc.xhtml',
      );
      content.AllFiles!['title.xhtml'] = EpubTextContentFile()
        ..FileName = 'title.xhtml'
        ..Content = titlePageXhtml
        ..ContentMimeType = 'application/xhtml+xml';
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'title_page'
        ..Href = 'title.xhtml'
        ..MediaType = 'application/xhtml+xml');
      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = 'title_page');

      final tocPageXhtml = XhtmlBuilder.buildTocPageXhtml(
        '$bookTitle - Table of Contents',
        navItems,
        cssHref,
      );
      content.AllFiles!['toc.xhtml'] = EpubTextContentFile()
        ..FileName = 'toc.xhtml'
        ..Content = tocPageXhtml
        ..ContentMimeType = 'application/xhtml+xml';
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'toc_page'
        ..Href = 'toc.xhtml'
        ..MediaType = 'application/xhtml+xml');
      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = 'toc_page');
      pkg.Guide!.Items!.add(EpubGuideReference()
        ..Href = 'toc.xhtml'
        ..Title = 'Table of Contents'
        ..Type = 'toc');
    }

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
      final chapterId = _getChapterId(exportData);
      final baseName =
          '${chapterId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.xhtml';
      final href = path.posix.join('xhtml', baseName);

      // The translatedBody from reconstructor contains plain body content (new format)
      // or may contain full HTML structure (old format for backward compatibility)
      final displayTitle = exportData.translatedTitle.isNotEmpty
          ? exportData.translatedTitle
          : exportData.title;

      // Front matter chapters use negative chapterIndex (set in orchestrator).
      // They should NOT get a <h1> heading injected — they already contain their
      // own structure (copyright, TOC, dedication, etc.).
      final isFrontMatter = exportData.chapterIndex < 0;

      // Detect if translatedBody already has full HTML structure (old format)
      final hasHtmlStructure = _hasFullHtmlStructure(exportData.translatedBody);

      // Restore image placeholders to actual img tags before merging
      final storedRefs = (jsonDecode(exportData.imageRefs) as List<dynamic>)
          .cast<String>();
      // Web pictures go into the book under a path of their own.
      final imageRefs = [
        for (final ref in storedRefs)
          webImages[ref] == null ? ref : webImagePath(webImages[ref]!),
      ];
      final restoredTranslatedBody = EpubParser.restoreImages(
        _dropWebImages(exportData.translatedBody, imageRefs),
        imageRefs,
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
              // Suppress the <h1> heading for front matter pages
              translatedChapterTitle: isFrontMatter ? null : displayTitle,
              pageType: isFrontMatter ? 'frontmatter' : 'chapter',
            );

      // Normalize the XHTML structure (for old format) or wrap with XHTML (for new format)
      // For EPUB sources we have no generated toc.xhtml, so don't inject a TOC link.
      final hasTocPage = sourceBook == null;
      final chapterXhtml = XhtmlBuilder.wrapChapterXhtml(
        bookTitle,
        displayTitle,
        '../$cssHref',
        mergedHtml,
        tocHref: (hasTocPage && !isFrontMatter) ? '../toc.xhtml' : null,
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

    // Copy images from source book (EPUB sources only), or the ones the
    // app kept from it when the file is gone.
    final sourceImages = <String, EpubByteContentFile>{
      ...?sourceBook?.Content?.Images,
      if (sourceBook == null)
        for (final MapEntry(:key, :value) in images.entries)
          key: EpubByteContentFile()
            ..FileName = key
            ..Content = value
            ..ContentMimeType = XhtmlBuilder.guessMediaType(key),
    };
    for (final picture in webImages.values) {
      final href = webImagePath(picture);
      sourceImages[href] = EpubByteContentFile()
        ..FileName = href
        ..Content = picture.bytes
        ..ContentMimeType = picture.mediaType;
    }
    if (addedCover != null && coverImageHref != null) {
      sourceImages[coverImageHref] = EpubByteContentFile()
        ..FileName = coverImageHref
        ..Content = addedCover.bytes
        ..ContentMimeType = addedCover.mediaType;
    }
    for (final entry in sourceImages.entries) {
      content.Images![entry.key] = entry.value;
      content.AllFiles![entry.key] = entry.value;

      final mediaType =
          entry.value.ContentMimeType ?? XhtmlBuilder.guessMediaType(entry.key);
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'img_${entry.key.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}'
        ..Href = entry.key
        ..MediaType = mediaType
        ..Properties = entry.key == coverImageHref ? 'cover-image' : null);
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

  /// Where a web picture (a web novel's illustration) goes in the book.
  static String webImagePath(StoredPicture picture) =>
      'Images/web/${picture.sha256.substring(0, 24)}'
      '${BookImageStore.extensionOf(picture.mediaType)}';

  /// Leaves out pictures still on the web (ones that could not be
  /// downloaded): the book only holds files it carries, and readers don't
  /// fetch remote ones.
  static String _dropWebImages(String body, List<String> imageRefs) {
    var result = body;
    for (var i = 0; i < imageRefs.length; i++) {
      final ref = imageRefs[i].toLowerCase();
      if (ref.startsWith('http://') || ref.startsWith('https://')) {
        result = result.replaceAll('{{IMG:$i}}', '');
      }
    }
    return result;
  }

  /// Helper method to detect if content already has full HTML structure
  /// Returns true if content contains opening and closing HTML tags
  bool _hasFullHtmlStructure(String content) {
    return RegExp(r'<html[\s>]', caseSensitive: false).hasMatch(content) &&
        RegExp(r'</html>', caseSensitive: false).hasMatch(content);
  }

  /// Helper method to get chapter ID from original filename or fallback to chapter index
  String _getChapterId(ChapterExportData exportData) {
    if (exportData.originalFilename != null && exportData.originalFilename!.isNotEmpty) {
      // Use the original filename without extension as the chapter ID
      final filename = path.basenameWithoutExtension(exportData.originalFilename!);
      // Sanitize the filename to make it safe for use as an ID
      return filename.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    } else {
      // Fallback to chapter index
      return 'chapter_${exportData.chapterIndex}';
    }
  }

  String _buildChapterRangeSubtitle(List<NavItem> navItems) {
    if (navItems.isEmpty) return 'chapters 1 to 1';

    final extracted = navItems
        .map((item) => _extractFirstChapterNumber(item.title))
        .whereType<int>()
        .toList();

    if (extracted.length == navItems.length) {
      final sorted = [...extracted]..sort();
      return 'chapters ${sorted.first} to ${sorted.last}';
    }

    return 'chapters 1 to ${navItems.length}';
  }

  int? _extractFirstChapterNumber(String title) {
    final match = RegExp(r'(\d+)').firstMatch(title);
    if (match == null) return null;
    return int.tryParse(match.group(1) ?? '');
  }

  /// Export using old schema (for backward compatibility)
  Future<File> exportAsText({
    required String bookId,
    required String outputPath,
  }) async {
    final book = await repository.getBook(bookId);
    if (book == null) {
      throw Exception('Book not found');
    }

    final translatedTitle = (book.translatedTitle ?? '').trim();
    final translatedAuthor = (book.translatedAuthor ?? '').trim();
    final bookTitle = translatedTitle.isNotEmpty ? translatedTitle : book.title;
    final bookAuthor = translatedAuthor.isNotEmpty
        ? translatedAuthor
        : (book.author ?? 'Unknown');

    final buffer = StringBuffer()
      ..writeln(bookTitle)
      ..writeln('by $bookAuthor')
      ..writeln('');

    // Load all chapters so partially translated chapters can still be exported
    // with available translated parts.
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
          // Skip chapters with no translated content yet.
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

    final file = File(outputPath);
    await file.writeAsString(buffer.toString());

    return file;
  }
}
