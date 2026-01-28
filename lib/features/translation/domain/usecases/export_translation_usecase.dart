import 'dart:io';
import 'package:epubx/epubx.dart';
import 'package:path/path.dart' as path;
import '../../data/repositories/translation_repository.dart';
import '../../../epub/domain/services/epub_parser.dart';
import '../../../epub/domain/services/xhtml_builder.dart';
import '../../../epub/domain/services/epub_zip_builder.dart';

/// Use case for exporting translated books
class ExportTranslationUsecase {
  final TranslationRepository repository;

  ExportTranslationUsecase({required this.repository});

  /// Export translated book as EPUB
  Future<File> exportAsEpub({
    required String bookId,
    required String outputPath,
    required EpubBook sourceBook,
  }) async {
    final metadata = await repository.getBookMetadata(bookId);
    if (metadata == null) {
      throw Exception('Book metadata not found');
    }

    final chapters = await repository.getTranslatedChaptersForBook(bookId);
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
      final coverXhtml = XhtmlBuilder.buildCoverXhtml(
        metadata.title,
        cssHref,
        null, // No cover image path in new schema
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
    }

    // Build navigation items
    final navItems = chapters.map((ch) {
      final chapterId = 'chapter_${ch.chapterIndex}';
      final chapterTitle = ch.chapterTitle ?? 'Untitled';
      final baseName = chapterId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_') +
          '.xhtml';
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
          chapterId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_') + '.xhtml';
      final href = path.posix.join('xhtml', baseName);

      final chapterXhtml = XhtmlBuilder.wrapChapterXhtml(
        metadata.title,
        chapter.chapterTitle,
        '../$cssHref',
        chapter.translatedContent,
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

    return file;
  }

  /// Export as plain text
  Future<File> exportAsText({
    required String bookId,
    required String outputPath,
  }) async {
    final metadata = await repository.getBookMetadata(bookId);
    if (metadata == null) {
      throw Exception('Book metadata not found');
    }

    final chapters = await repository.getTranslatedChaptersForBook(bookId);
    if (chapters.isEmpty) {
      throw Exception('No translated chapters found');
    }

    final buffer = StringBuffer()
      ..writeln(metadata.title)
      ..writeln('by ${metadata.author}')
      ..writeln('');

    for (final chapter in chapters) {
      buffer
        ..writeln('=== ${chapter.chapterTitle} ===')
        ..writeln(XhtmlBuilder.stripHtml(chapter.translatedContent))
        ..writeln('');
    }

    final file = File(outputPath);
    await file.writeAsString(buffer.toString());

    return file;
  }
}
