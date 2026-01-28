import 'dart:convert';
import 'package:epubx/epubx.dart';
import 'package:path/path.dart' as path;
import '../features/epub/domain/services/xhtml_builder.dart';
import '../features/epub/domain/services/epub_zip_builder.dart';

/// Coordinator for EPUB export that delegates to specialized builders
class EpubExporterRefactored {
  /// Build a minimal, valid EPUB from translated chapters
  static List<int>? buildFromScratch({
    required String title,
    required String author,
    required String language,
    required List<TranslatedChapterLite> chapters,
    String? coverImageHref,
    EpubBook? sourceBook,
  }) {
    if (chapters.isEmpty) return null;

    final book = EpubBook()
      ..Title = title
      ..Author = author
      ..AuthorList = [author];

    final schema = EpubSchema()..ContentDirectoryPath = '';

    final pkg = EpubPackage()
      ..Metadata = EpubMetadata()
      ..Manifest = (EpubManifest()..Items = [])
      ..Spine = (EpubSpine()
        ..Items = []
        ..TableOfContents = 'ncx')
      ..Guide = (EpubGuide()..Items = [])
      ..Version = EpubVersion.Epub3;

    _ensurePackageDefaults(pkg, title, language);

    final content = EpubContent()
      ..Html = <String, EpubTextContentFile>{}
      ..AllFiles = <String, EpubContentFile>{};

    const cssHref = 'style/book.css';

    // Add cover page
    _addCoverPage(
      content: content,
      pkg: pkg,
      title: title,
      cssHref: cssHref,
      coverImageHref: coverImageHref,
      sourceBook: sourceBook,
    );

    // Add navigation document
    _addNavigationDocument(
      content: content,
      pkg: pkg,
      title: title,
      chapters: chapters,
    );

    // Add translated chapters
    _addTranslatedChapters(
      content: content,
      pkg: pkg,
      title: title,
      author: author,
      cssHref: cssHref,
      chapters: chapters,
    );

    // Copy images from source
    if (sourceBook?.Content?.Images != null) {
      _copyImages(content: content, pkg: pkg, sourceBook: sourceBook!);
    }

    // Add CSS
    _addStylesheet(content: content, pkg: pkg, cssHref: cssHref);

    // Add NCX for compatibility
    _addNcxDocument(
      content: content,
      pkg: pkg,
      title: title,
      author: author,
      chapters: chapters,
    );

    _ensurePackageDefaults(pkg, title, language);
    book.Schema = schema..Package = pkg;
    book.Content = content;

    return EpubZipBuilder.buildEpubZip(book, content, pkg);
  }

  /// Plain text export (UTF-8), simple headings per chapter
  static List<int> buildPlainText({
    required String title,
    required String author,
    required List<TranslatedChapterLite> chapters,
  }) {
    final b = StringBuffer()
      ..writeln(title)
      ..writeln('by $author')
      ..writeln('');
    for (final ch in chapters) {
      b
        ..writeln('=== ${ch.title} ===')
        ..writeln(XhtmlBuilder.stripHtml(ch.html))
        ..writeln('');
    }
    return utf8.encode(b.toString());
  }

  static void _addCoverPage({
    required EpubContent content,
    required EpubPackage pkg,
    required String title,
    required String cssHref,
    String? coverImageHref,
    EpubBook? sourceBook,
  }) {
    String? sourceCoverHref;
    if (sourceBook?.Content?.Html != null) {
      sourceCoverHref = XhtmlBuilder.findSourceCoverHref(sourceBook!);
    }

    if (sourceCoverHref != null &&
        sourceCoverHref.isNotEmpty &&
        sourceBook!.Content!.Html![sourceCoverHref] != null) {
      final cssHrefForCover =
          XhtmlBuilder.relativeCssHref(sourceCoverHref, cssHref);
      final srcCoverFile = sourceBook.Content!.Html![sourceCoverHref]!;
      String coverContent = srcCoverFile.Content!;
      coverContent = XhtmlBuilder.normalizeCss(coverContent, cssHrefForCover);

      content.AllFiles![sourceCoverHref] = EpubTextContentFile()
        ..FileName = sourceCoverHref
        ..Content = coverContent
        ..ContentMimeType = 'application/xhtml+xml';
      content.Html![sourceCoverHref] =
          content.AllFiles![sourceCoverHref]! as EpubTextContentFile;

      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'cover'
        ..Href = sourceCoverHref
        ..MediaType = 'application/xhtml+xml');
      pkg.Spine!.Items!.add(EpubSpineItemRef()
        ..IdRef = 'cover'
        ..IsLinear = true);
      pkg.Guide!.Items!.add(EpubGuideReference()
        ..Href = sourceCoverHref
        ..Title = 'Cover'
        ..Type = 'cover');
    } else {
      // Generate cover
      final coverXhtml =
          XhtmlBuilder.buildCoverXhtml(title, cssHref, coverImageHref);
      const coverHref = 'cover.xhtml';
      content.AllFiles![coverHref] = EpubTextContentFile()
        ..FileName = coverHref
        ..Content = coverXhtml
        ..ContentMimeType = 'application/xhtml+xml';
      content.Html![coverHref] =
          content.AllFiles![coverHref]! as EpubTextContentFile;

      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'cover'
        ..Href = coverHref
        ..MediaType = 'application/xhtml+xml'
        ..Properties = 'cover');
      pkg.Spine!.Items!.add(EpubSpineItemRef()..IdRef = 'cover');
      pkg.Guide!.Items!.add(EpubGuideReference()
        ..Href = coverHref
        ..Title = 'Cover'
        ..Type = 'cover');
    }
  }

  static void _addNavigationDocument({
    required EpubContent content,
    required EpubPackage pkg,
    required String title,
    required List<TranslatedChapterLite> chapters,
  }) {
    final navItems = chapters.asMap().entries.map((e) {
      final i = e.key;
      final ch = e.value;
      final baseName = (ch.originalFilename != null &&
              ch.originalFilename!.isNotEmpty)
          ? path.basename(ch.originalFilename!)
          : 'chapter-${(i + 1).toString().padLeft(3, '0')}.xhtml';
      final href = path.posix.join('xhtml', baseName);
      return NavItem(title: ch.title, href: href);
    }).toList();

    final navXhtml = XhtmlBuilder.buildNavXhtml(title, navItems);
    const navHref = 'nav.xhtml';

    content.AllFiles![navHref] = EpubTextContentFile()
      ..FileName = navHref
      ..Content = navXhtml
      ..ContentMimeType = 'application/xhtml+xml';
    content.Html![navHref] =
        content.AllFiles![navHref]! as EpubTextContentFile;

    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'nav'
      ..Href = navHref
      ..MediaType = 'application/xhtml+xml'
      ..Properties = 'nav');
  }

  static void _addTranslatedChapters({
    required EpubContent content,
    required EpubPackage pkg,
    required String title,
    required String author,
    required String cssHref,
    required List<TranslatedChapterLite> chapters,
  }) {
    for (var i = 0; i < chapters.length; i++) {
      final ch = chapters[i];
      final baseName = (ch.originalFilename != null &&
              ch.originalFilename!.isNotEmpty)
          ? path.basename(ch.originalFilename!)
          : 'chapter-${(i + 1).toString().padLeft(3, '0')}.xhtml';
      final href = path.posix.join('xhtml', baseName);
      final id = 'chapter-$i';

      final cssRelative = XhtmlBuilder.relativeCssHref(href, cssHref);
      final chapterXhtml =
          XhtmlBuilder.wrapChapterXhtml(title, ch.title, cssRelative, ch.html);

      content.AllFiles![href] = EpubTextContentFile()
        ..FileName = href
        ..Content = chapterXhtml
        ..ContentMimeType = 'application/xhtml+xml';
      content.Html![href] = content.AllFiles![href]! as EpubTextContentFile;

      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = id
        ..Href = href
        ..MediaType = 'application/xhtml+xml');
      pkg.Spine!.Items!.add(EpubSpineItemRef()
        ..IdRef = id
        ..IsLinear = true);
    }
  }

  static void _copyImages({
    required EpubContent content,
    required EpubPackage pkg,
    required EpubBook sourceBook,
  }) {
    final sourceImages = sourceBook.Content?.Images ?? {};
    for (final entry in sourceImages.entries) {
      final imageFile = entry.value;
      content.Images ??= {};
      content.Images![entry.key] = imageFile;
      content.AllFiles![entry.key] = imageFile;

      final mediaType = XhtmlBuilder.guessMediaType(entry.key);
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'img_${entry.key.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}'
        ..Href = entry.key
        ..MediaType = mediaType);
    }
  }

  static void _addStylesheet({
    required EpubContent content,
    required EpubPackage pkg,
    required String cssHref,
  }) {
    final cssContent = XhtmlBuilder.getDefaultCss();
    content.AllFiles![cssHref] = EpubTextContentFile()
      ..FileName = cssHref
      ..Content = cssContent
      ..ContentMimeType = 'text/css';

    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'css'
      ..Href = cssHref
      ..MediaType = 'text/css');
  }

  static void _addNcxDocument({
    required EpubContent content,
    required EpubPackage pkg,
    required String title,
    required String author,
    required List<TranslatedChapterLite> chapters,
  }) {
    final navItems = chapters.asMap().entries.map((e) {
      final i = e.key;
      final ch = e.value;
      final baseName = (ch.originalFilename != null &&
              ch.originalFilename!.isNotEmpty)
          ? path.basename(ch.originalFilename!)
          : 'chapter-${(i + 1).toString().padLeft(3, '0')}.xhtml';
      final href = path.posix.join('xhtml', baseName);
      return NavItem(title: ch.title, href: href);
    }).toList();

    const ncxHref = 'toc.ncx';
    final uuid = EpubZipBuilder.pseudoUuid();
    final ncxXml = XhtmlBuilder.buildNcx(title, author, navItems, uuid);

    content.AllFiles![ncxHref] = EpubTextContentFile()
      ..FileName = ncxHref
      ..Content = ncxXml
      ..ContentMimeType = 'application/x-dtbncx+xml';

    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'ncx'
      ..Href = ncxHref
      ..MediaType = 'application/x-dtbncx+xml');
  }

  static void _ensurePackageDefaults(
      EpubPackage pkg, String title, String language) {
    pkg.Metadata ??= EpubMetadata();
    pkg.Manifest ??= EpubManifest();
    pkg.Manifest!.Items ??= [];
    pkg.Spine ??= EpubSpine();
    pkg.Spine!.Items ??= [];
    pkg.Spine!.TableOfContents ??= 'ncx';
    pkg.Guide ??= EpubGuide();
    pkg.Guide!.Items ??= [];
    pkg.Version ??= EpubVersion.Epub3;

    pkg.Metadata!.Titles ??= [];
    try {
      pkg.Metadata!.Languages ??= [];
    } catch (_) {}

    if (!(pkg.Metadata!.Titles!.contains(title))) {
      pkg.Metadata!.Titles!.add(title);
    }
    try {
      if (!(pkg.Metadata!.Languages!.contains(language))) {
        pkg.Metadata!.Languages!.add(language);
      }
    } catch (_) {}
  }
}

class TranslatedChapterLite {
  final String title;
  final String html;
  final String? originalFilename;

  TranslatedChapterLite({
    required this.title,
    required this.html,
    this.originalFilename,
  });
}
