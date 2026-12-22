import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:epubx/epubx.dart';
import 'package:path/path.dart' as path;
import '../../../../core/language/languages.dart';
import '../../../books/data/book_image_store.dart';
import '../../../books/domain/book_details_service.dart' show BookDetailsOf;
import '../services/translation_engine.dart';
import '../../data/repositories/translation_repository.dart';
import '../../../../core/database/app_database.dart' show Chapter;
import '../../../paragraphs/data/chapter_texts.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../../../epub/domain/services/xhtml_builder.dart';
import '../../../epub/domain/services/epub_zip_builder.dart';
import '../../../epub/domain/services/epub_parser.dart';
import '../services/html_processor.dart';

/// Use case for exporting translated books
class ExportTranslationUsecase {
  final TranslationRepository repository;

  ExportTranslationUsecase({required this.repository});

  /// The chapters with any text translated, in order: those of [only], by
  /// index, or all. With [originalLanguage] each paragraph is followed by
  /// its original.
  Future<List<_ExportChapter>> _translatedChapters(
    String bookId, {
    Set<int>? only,
    String? originalLanguage,
  }) async {
    final texts = {
      for (final text in await repository.db.chapterTexts(bookId))
        text.chapterId: text,
    };
    return [
      for (final chapter in await repository.getChaptersByBook(bookId))
        if (only == null || only.contains(chapter.chapterIndex))
          if (texts[chapter.id] case final text? when text.hasTranslation)
            _ExportChapter(chapter, text, originalLanguage),
    ];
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
  ///
  /// [chapters] limits it to some chapters, by index. [withOriginal] puts
  /// each paragraph's original under it.
  Future<File> exportAsEpub({
    required String bookId,
    required String outputPath,
    EpubBook? sourceBook,
    Map<String, Uint8List> images = const {},
    Map<String, StoredPicture> webImages = const {},
    BookCoverPicture? cover,
    Set<int>? chapters,
    bool withOriginal = false,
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

    final exportDataList = await _translatedChapters(
      bookId,
      only: chapters,
      originalLanguage: !withOriginal
          ? null
          : Languages.isKnown(book.language)
          ? book.language
          : Languages.japanese,
    );
    if (exportDataList.isEmpty) {
      throw Exception('No translated chapters found');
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
    pkg.Manifest!.Items!.add(
      EpubManifestItem()
        ..Id = 'css'
        ..Href = cssHref
        ..MediaType = 'text/css',
    );

    // The cover picture's place in the book, and whether the book gets a
    // cover page of its own (rather than the source EPUB's).
    String? coverImageHref;
    StoredPicture? addedCover;
    var ownCoverPage = false;
    if (cover != null) {
      final sourceImageKeys = sourceBook?.Content?.Images?.keys ?? const [];
      final inSource =
          BookImageStore.isWebRef(cover.path) ||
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
      pkg.Manifest!.Items!.add(
        EpubManifestItem()
          ..Id = 'cover_page'
          ..Href = coverPageHref
          ..MediaType = 'application/xhtml+xml',
      );
      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = 'cover_page');
      pkg.Guide!.Items!.add(
        EpubGuideReference()
          ..Href = coverPageHref
          ..Title = 'Cover'
          ..Type = 'cover',
      );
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

      final srcManifest = sourceBook.Schema?.Package?.Manifest?.Items ?? [];
      final srcSpine = sourceBook.Schema?.Package?.Spine?.Items ?? [];
      final idToHref = <String, String>{
        for (final item in srcManifest)
          if (item.Id != null && item.Href != null) item.Id!: item.Href!,
      };
      final srcHtmlFiles = sourceBook.Content?.Html ?? {};

      for (final spineItem in srcSpine) {
        final href = spineItem.IdRef != null
            ? idToHref[spineItem.IdRef!]
            : null;
        if (href == null || !frontMatterHrefs.contains(href)) continue;

        final file = srcHtmlFiles[href];
        if (file == null || (file.Content?.isEmpty ?? true)) continue;

        final cssRel = XhtmlBuilder.relativeCssHref(href, cssHref);
        final normalizedContent = XhtmlBuilder.normalizeCss(
          file.Content!,
          cssRel,
        );
        final safeId = 'fm_${href.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}';

        content.AllFiles![href] = EpubTextContentFile()
          ..FileName = href
          ..Content = normalizedContent
          ..ContentMimeType = 'application/xhtml+xml';
        pkg.Manifest!.Items!.add(
          EpubManifestItem()
            ..Id = safeId
            ..Href = href
            ..MediaType = 'application/xhtml+xml',
        );
        pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = safeId);
      }
    }

    // Build navigation items
    final navItems = exportDataList.map((ch) {
      final chapterId = _getChapterId(ch);
      final chapterTitle = ch.translatedTitle.isNotEmpty
          ? ch.translatedTitle
          : ch.title;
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
      pkg.Manifest!.Items!.add(
        EpubManifestItem()
          ..Id = 'title_page'
          ..Href = 'title.xhtml'
          ..MediaType = 'application/xhtml+xml',
      );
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
      pkg.Manifest!.Items!.add(
        EpubManifestItem()
          ..Id = 'toc_page'
          ..Href = 'toc.xhtml'
          ..MediaType = 'application/xhtml+xml',
      );
      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = 'toc_page');
      pkg.Guide!.Items!.add(
        EpubGuideReference()
          ..Href = 'toc.xhtml'
          ..Title = 'Table of Contents'
          ..Type = 'toc',
      );
    }

    // Add navigation document
    final navXhtml = XhtmlBuilder.buildNavXhtml(bookTitle, navItems);
    content.AllFiles!['nav.xhtml'] = EpubTextContentFile()
      ..FileName = 'nav.xhtml'
      ..Content = navXhtml
      ..ContentMimeType = 'application/xhtml+xml';
    pkg.Manifest!.Items!.add(
      EpubManifestItem()
        ..Id = 'nav'
        ..Href = 'nav.xhtml'
        ..MediaType = 'application/xhtml+xml'
        ..Properties = 'nav',
    );

    // Add chapters
    for (final exportData in exportDataList) {
      final chapterId = _getChapterId(exportData);
      final baseName =
          '${chapterId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.xhtml';
      final href = path.posix.join('xhtml', baseName);

      final displayTitle = exportData.translatedTitle.isNotEmpty
          ? exportData.translatedTitle
          : exportData.title;

      // Front matter chapters use negative chapterIndex (set in orchestrator).
      // They should NOT get a <h1> heading injected — they already contain their
      // own structure (copyright, TOC, dedication, etc.).
      final isFrontMatter = exportData.chapter.chapterIndex < 0;

      // Restore image placeholders to actual img tags before merging
      final storedRefs =
          (jsonDecode(exportData.chapter.imageRefs) as List<dynamic>)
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

      final mergedHtml = HtmlProcessor.mergeTranslatedHtml(
        htmlPrefix: exportData.chapter.htmlPrefix,
        htmlSuffix: exportData.chapter.htmlSuffix,
        translatedBody: restoredTranslatedBody,
        bookTitle: bookTitle,
        // Suppress the <h1> heading for front matter pages
        translatedChapterTitle: isFrontMatter ? null : displayTitle,
        pageType: isFrontMatter ? 'frontmatter' : 'chapter',
      );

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

      pkg.Manifest!.Items!.add(
        EpubManifestItem()
          ..Id = chapterId
          ..Href = href
          ..MediaType = 'application/xhtml+xml',
      );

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
      pkg.Manifest!.Items!.add(
        EpubManifestItem()
          ..Id = 'img_${entry.key.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}'
          ..Href = entry.key
          ..MediaType = mediaType
          ..Properties = entry.key == coverImageHref ? 'cover-image' : null,
      );
    }

    // Add NCX for compatibility
    const ncxHref = 'toc.ncx';
    final uuid = EpubZipBuilder.pseudoUuid();
    final ncxXml = XhtmlBuilder.buildNcx(bookTitle, bookAuthor, navItems, uuid);
    content.AllFiles![ncxHref] = EpubTextContentFile()
      ..FileName = ncxHref
      ..Content = ncxXml
      ..ContentMimeType = 'application/x-dtbncx+xml';
    pkg.Manifest!.Items!.add(
      EpubManifestItem()
        ..Id = 'ncx'
        ..Href = ncxHref
        ..MediaType = 'application/x-dtbncx+xml',
    );

    epubBook.Schema = EpubSchema()..Package = pkg;
    epubBook.Content = content;

    // Build ZIP
    final epubBytes = EpubZipBuilder.buildEpubZip(epubBook, content, pkg);

    // Write to file
    final file = File(outputPath);
    await file.writeAsBytes(epubBytes);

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

  /// Helper method to get chapter ID from original filename or fallback to chapter index
  String _getChapterId(_ExportChapter exportData) {
    if (exportData.chapter.originalFilename != null &&
        exportData.chapter.originalFilename!.isNotEmpty) {
      // Use the original filename without extension as the chapter ID
      final filename = path.basenameWithoutExtension(
        exportData.chapter.originalFilename!,
      );
      // Sanitize the filename to make it safe for use as an ID
      return filename.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    } else {
      // Fallback to chapter index
      return 'chapter_${exportData.chapter.chapterIndex}';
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

  /// Exports the translated text on its own, as Markdown or, without
  /// [markdown], as plain text.
  Future<File> exportAsText({
    required String bookId,
    required String outputPath,
    Set<int>? chapters,
    bool markdown = false,
  }) async {
    final book = await repository.getBook(bookId);
    if (book == null) {
      throw Exception('Book not found');
    }
    final translated = await _translatedChapters(bookId, only: chapters);
    if (translated.isEmpty) throw Exception('No translated chapters found');

    final author = (book.translatedAuthor ?? '').trim().isNotEmpty
        ? book.translatedAuthor!.trim()
        : (book.author ?? '').trim();
    final parts = <String>[
      markdown ? '# ${book.shownTitle}' : book.shownTitle,
      if (author.isNotEmpty) markdown ? '*$author*' : 'by $author',
      for (final chapter in translated) ...[
        markdown
            ? '## ${chapter.text.shownTitle}'
            : '=== ${chapter.text.shownTitle} ===',
        markdown
            ? chapter.text.renderMarkdown()
            : _plain(chapter.text.renderMarkdown()),
      ],
    ];
    final file = File(outputPath);
    await file.writeAsString('${parts.join('\n\n')}\n');
    return file;
  }

  /// [markdown] without its marks.
  static String _plain(String markdown) => [
    for (final paragraph in markdown.split('\n\n'))
      paragraph == '* * *'
          ? paragraph
          : TranslationEngine.renderPage(paragraph)
                .replaceAll(RegExp(r'<[^>]+>'), '')
                .replaceAll('&lt;', '<')
                .replaceAll('&gt;', '>')
                .replaceAll('&quot;', '"')
                .replaceAll('&amp;', '&')
                .trim(),
  ].join('\n\n');
}

/// A chapter with its text, on its way into a file.
class _ExportChapter {
  _ExportChapter(this.chapter, this.text, this.originalLanguage);

  final Chapter chapter;
  final ChapterText text;
  final String? originalLanguage;

  String get title => chapter.title;
  String get translatedTitle => chapter.translatedTitle;
  late final String translatedBody = text.renderTranslation(
    originalLanguage: originalLanguage,
  );
}
