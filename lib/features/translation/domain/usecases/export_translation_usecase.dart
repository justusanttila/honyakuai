import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:epubx/epubx.dart';
import 'package:path/path.dart' as p;
import '../../../../core/language/languages.dart';
import '../../../../core/utils/escaped_path.dart';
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
      for (final text in await repository.db.chapterTexts(bookId, only: only))
        text.chapterId: text,
    };
    return [
      for (final chapter in await repository.getChaptersByBook(bookId))
        if (only == null || only.contains(chapter.chapterIndex))
          if (texts[chapter.id] case final text? when text.hasTranslation)
            _ExportChapter(chapter, text, originalLanguage),
    ];
  }

  /// Exports the translated book as an EPUB, built from what is stored:
  /// a title page, contents, the chapters, and the pictures kept with the
  /// book ([images], an EPUB's own, and [webImages]).
  ///
  /// [cover] is the book's cover, shown on a page of its own at the start.
  ///
  /// [chapters] limits it to some chapters, by index. [withOriginal] puts
  /// each paragraph's original under it. [language] is the one it was
  /// translated into, for the reading app's dictionary and voice.
  Future<File> exportAsEpub({
    required String bookId,
    required String outputPath,
    Map<String, Uint8List> images = const {},
    Map<String, StoredPicture> webImages = const {},
    BookCoverPicture? cover,
    Set<int>? chapters,
    bool withOriginal = false,
    String language = Languages.english,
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
    final uuid = EpubZipBuilder.pseudoUuid();
    pkg.Metadata = EpubMetadata()..Languages = [language];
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

    // Where the pictures the book's file came with go. Their stored paths are
    // addresses, which may hold escapes (`cover%20page.jpg`).
    final placed = _Unique();
    final ownImages = {
      for (final path in images.keys)
        path: placed.of(BookImageStore.cleanPath(unescapedPath(path))),
    };

    // The cover picture's place in the book.
    String? coverImageHref;
    StoredPicture? addedCover;
    if (cover != null) {
      final web = webImages[cover.path];
      if (web != null) {
        coverImageHref = webImagePath(web);
      } else if (images.containsKey(cover.path)) {
        coverImageHref = ownImages[cover.path];
      } else {
        addedCover = cover.picture;
        coverImageHref = placed.of(
          'Images/cover${BookImageStore.extensionOf(cover.picture.mediaType)}',
        );
      }
    }
    if (coverImageHref != null) {
      const coverPageHref = 'cover.xhtml';
      content.AllFiles![coverPageHref] = EpubTextContentFile()
        ..FileName = coverPageHref
        ..Content = XhtmlBuilder.buildCoverXhtml(
          bookTitle,
          cssHref,
          _address(coverImageHref),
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

    // Build navigation items
    final names = _Unique();
    final navItems = [
      for (final chapter in exportDataList)
        NavItem(
          title: chapter.shownTitle,
          href: 'xhtml/${names.of('${_fileName(chapter)}.xhtml')}',
        ),
    ];

    // The title page and the contents to read.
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
    for (final (i, exportData) in exportDataList.indexed) {
      final chapterId = 'chapter_${i + 1}';
      final href = navItems[i].href;
      final displayTitle = exportData.shownTitle;

      // Front matter chapters use negative chapterIndex (set in orchestrator).
      // They should NOT get a <h1> heading injected — they already contain their
      // own structure (copyright, TOC, dedication, etc.).
      final isFrontMatter = exportData.chapter.chapterIndex < 0;

      // Restore image placeholders to actual img tags before merging
      final storedRefs =
          (jsonDecode(exportData.chapter.imageRefs) as List<dynamic>)
              .cast<String>();
      final restoredTranslatedBody = EpubParser.restoreImages(
        _withoutDeadLinks(exportData.translatedBody),
        [
          for (final ref in storedRefs)
            switch (webImages[ref]) {
              final web? => '../${_address(webImagePath(web))}',
              null => _pictureAt(ref, exportData.chapter.sourceHref, ownImages),
            },
        ],
      );
      // A page that is only a picture has no heading over it.
      final hasHeading =
          !isFrontMatter &&
          !HtmlProcessor.isImageOnlyContent(restoredTranslatedBody);

      final mergedHtml = HtmlProcessor.mergeTranslatedHtml(
        htmlPrefix: exportData.chapter.htmlPrefix,
        htmlSuffix: exportData.chapter.htmlSuffix,
        translatedBody: restoredTranslatedBody,
        bookTitle: bookTitle,
        // Suppress the <h1> heading for front matter pages
        translatedChapterTitle: isFrontMatter ? null : displayTitle,
        pageType: isFrontMatter ? 'frontmatter' : 'chapter',
      );

      final chapterXhtml = XhtmlBuilder.wrapChapterXhtml(
        bookTitle,
        displayTitle,
        '../$cssHref',
        mergedHtml,
        tocHref: hasHeading ? '../toc.xhtml' : null,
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

    // The pictures kept with the book.
    final sourceImages = <String, EpubByteContentFile>{
      for (final MapEntry(:key, :value) in images.entries)
        ownImages[key]!: EpubByteContentFile()
          ..FileName = ownImages[key]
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
    final imageIds = _Unique();
    for (final entry in sourceImages.entries) {
      content.Images![entry.key] = entry.value;
      content.AllFiles![entry.key] = entry.value;

      final mediaType =
          entry.value.ContentMimeType ?? XhtmlBuilder.guessMediaType(entry.key);
      pkg.Manifest!.Items!.add(
        EpubManifestItem()
          ..Id = imageIds.of(
            'img_${entry.key.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}',
          )
          ..Href = _address(entry.key)
          ..MediaType = mediaType
          ..Properties = entry.key == coverImageHref ? 'cover-image' : null,
      );
    }

    // Add NCX for compatibility
    const ncxHref = 'toc.ncx';
    final ncxXml = XhtmlBuilder.buildNcx(
      bookTitle,
      bookAuthor,
      navItems,
      'urn:uuid:$uuid',
    );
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

    for (final file in content.AllFiles!.values) {
      if (file is EpubTextContentFile && file.FileName!.endsWith('.xhtml')) {
        file.Content = _inLanguage(file.Content!, language);
      }
    }

    epubBook.Schema = EpubSchema()..Package = pkg;
    epubBook.Content = content;

    // Build ZIP
    final epubBytes = EpubZipBuilder.buildEpubZip(
      epubBook,
      content,
      pkg,
      uuid: uuid,
    );

    // Write to file
    final file = File(outputPath);
    await file.writeAsBytes(epubBytes);

    return file;
  }

  /// Where a web picture (a web novel's illustration) goes in the book.
  static String webImagePath(StoredPicture picture) =>
      'Images/web/${picture.sha256.substring(0, 24)}'
      '${BookImageStore.extensionOf(picture.mediaType)}';

  /// The address of the file at [path] of the book, with what an address
  /// can't hold as it is (spaces, Japanese) escaped.
  static String _address(String path) =>
      path.split('/').map(Uri.encodeComponent).join('/');

  /// The address, from a chapter's page, of the picture that the chapter in
  /// the book's file at [sourceHref] calls [ref]. Null for one the book
  /// doesn't have, such as one still on the web: readers don't fetch those.
  static String? _pictureAt(
    String ref,
    String sourceHref,
    Map<String, String> ownImages,
  ) {
    if (RegExp(r'^(?:https?:)?//', caseSensitive: false).hasMatch(ref)) {
      return null;
    }
    if (ref.toLowerCase().startsWith('data:')) return ref;
    final path = BookImageStore.matchPath(
      ownImages.values,
      p.posix.normalize(
        p.posix.join(
          p.posix.dirname(unescapedPath(sourceHref)),
          unescapedPath(ref.split('#').first),
        ),
      ),
      (path) => path,
    );
    return path == null ? null : '../${_address(path)}';
  }

  /// [html] without its links to the original book's other pages, which have
  /// other names here. Their words stay.
  static String _withoutDeadLinks(String html) => html.replaceAllMapped(
    RegExp(r'<a href="(?!https?:|mailto:)[^"]*">(.*?)</a>', dotAll: true),
    (m) => m.group(1)!,
  );

  /// [page] with [language] as its language, whatever it said before.
  static String _inLanguage(String page, String language) => page
      .replaceFirstMapped(RegExp(r'<html\b[^>]*>', caseSensitive: false), (m) {
        final tag = m
            .group(0)!
            .replaceAll(
              RegExp(
                r'''\s(?:xml:)?lang\s*=\s*(?:"[^"]*"|'[^']*')''',
                caseSensitive: false,
              ),
              '',
            );
        return '${tag.substring(0, tag.length - 1).trimRight()} '
            'lang="$language" xml:lang="$language">';
      });

  /// The name of a chapter's page: its name in the book's own file, or its
  /// number when that has no Latin letters or digits to go by.
  static String _fileName(_ExportChapter chapter) {
    final name = p
        .basenameWithoutExtension(chapter.chapter.originalFilename ?? '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    return name.replaceAll('_', '').isEmpty
        ? 'chapter_${chapter.chapter.chapterIndex}'.replaceAll('-', '_')
        : name;
  }

  String _buildChapterRangeSubtitle(List<NavItem> navItems) {
    if (navItems.isEmpty) return 'chapters 1 to 1';

    final extracted = navItems
        .map((item) => _extractFirstChapterNumber(item.title))
        .whereType<int>()
        .toList();

    // Numbers that don't go up are something else, such as a year.
    if (extracted.length == navItems.length &&
        extracted.indexed.every(
          (n) => n.$1 == 0 || extracted[n.$1 - 1] < n.$2,
        )) {
      return 'chapters ${extracted.first} to ${extracted.last}';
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
        markdown ? '## ${chapter.shownTitle}' : '=== ${chapter.shownTitle} ===',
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

  /// The chapter's title, or its number for one without.
  String get shownTitle =>
      text.shownTitle.isEmpty ? 'Chapter ${text.number}' : text.shownTitle;
  late final String translatedBody = text.renderTranslation(
    originalLanguage: originalLanguage,
  );
}

/// Gives out names that are there once, whatever their case: some devices
/// unpack `A.xhtml` over `a.xhtml`.
class _Unique {
  final _taken = <String>{};

  /// [name], or with a number before its extension when it is taken.
  String of(String name) {
    var free = name;
    for (var n = 2; !_taken.add(free.toLowerCase()); n++) {
      free = '${p.posix.withoutExtension(name)}_$n${p.posix.extension(name)}';
    }
    return free;
  }
}
