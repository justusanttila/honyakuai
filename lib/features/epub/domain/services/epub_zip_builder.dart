import 'dart:convert';
import 'dart:math';
import 'package:archive/archive.dart';
import 'package:epubx/epubx.dart';

/// Builds EPUB ZIP archives
class EpubZipBuilder {
  static final _controls = RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]');

  /// Build a proper EPUB ZIP archive with correct container.xml. [uuid] is the
  /// book's identifier.
  static List<int> buildEpubZip(
    EpubBook book,
    EpubContent content,
    EpubPackage pkg, {
    required String uuid,
  }) {
    final archive = Archive();

    // 1. mimetype (MUST be first, uncompressed)
    archive.addFile(
      ArchiveFile(
        'mimetype',
        utf8.encode('application/epub+zip').length,
        utf8.encode('application/epub+zip'),
      )..compress = false,
    );

    // 2. META-INF/container.xml (points to content.opf at root)
    const containerXml = '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''';
    archive.addFile(
      ArchiveFile(
        'META-INF/container.xml',
        utf8.encode(containerXml).length,
        utf8.encode(containerXml),
      ),
    );

    // 3. content.opf (package document)
    final opfXml = buildContentOpf(
      book,
      pkg,
      uuid: uuid,
    ).replaceAll(_controls, '');
    archive.addFile(
      ArchiveFile(
        'content.opf',
        utf8.encode(opfXml).length,
        utf8.encode(opfXml),
      ),
    );

    // 4. Add all content files from EpubContent
    if (content.AllFiles != null) {
      for (final entry in content.AllFiles!.entries) {
        final file = entry.value;
        List<int> bytes;

        if (file is EpubTextContentFile) {
          // A stray control character keeps a strict reader from opening the
          // page.
          bytes = utf8.encode((file.Content ?? '').replaceAll(_controls, ''));
        } else if (file is EpubByteContentFile) {
          bytes = file.Content ?? [];
        } else {
          continue; // Skip unknown types
        }

        archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
      }
    }

    // Encode archive to ZIP
    return ZipEncoder().encode(archive) ?? [];
  }

  /// Generate content.opf XML from EpubPackage. [uuid] tells the book apart, the
  /// same as in its table of contents.
  static String buildContentOpf(
    EpubBook book,
    EpubPackage pkg, {
    required String uuid,
  }) {
    final language = escape(pkg.Metadata?.Languages?.firstOrNull ?? 'en');
    final title = escape(book.Title ?? 'Untitled');
    final author = escape(book.Author ?? 'Unknown');

    // Build manifest items
    final manifestItems =
        pkg.Manifest?.Items
            ?.map((item) {
              final id = escape(item.Id ?? '');
              final href = escape(item.Href ?? '');
              final mediaType = escape(item.MediaType ?? '');
              final props =
                  item.Properties != null && item.Properties!.isNotEmpty
                  ? ' properties="${escape(item.Properties!)}"'
                  : '';
              return '    <item id="$id" href="$href" media-type="$mediaType"$props/>';
            })
            .join('\n') ??
        '';

    // Build spine items
    final spineItems =
        pkg.Spine?.Items
            ?.map((item) {
              final idRef = escape(item.IdRef ?? '');
              return '    <itemref idref="$idRef"/>';
            })
            .join('\n') ??
        '';

    final tocId = pkg.Spine?.TableOfContents ?? 'ncx';

    // EPUB 2 readers find the cover picture by this meta.
    final coverItem = pkg.Manifest?.Items
        ?.where((i) => (i.Properties ?? '').split(' ').contains('cover-image'))
        .firstOrNull;
    final coverMeta = coverItem?.Id == null
        ? ''
        : '\n    <meta name="cover" content="${escape(coverItem!.Id!)}"/>';

    return '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="book-id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="book-id">urn:uuid:$uuid</dc:identifier>
    <dc:title>$title</dc:title>
    <dc:creator>$author</dc:creator>
    <dc:language>$language</dc:language>
    <meta property="dcterms:modified">${DateTime.now().toUtc().toIso8601String().split('.')[0]}Z</meta>$coverMeta
  </metadata>
  <manifest>
$manifestItems
  </manifest>
  <spine toc="$tocId">
$spineItems
  </spine>
</package>''';
  }

  /// Escape XML special characters
  static String escape(String s) {
    return s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
  }

  /// Generate pseudo UUID
  static String pseudoUuid() {
    final rnd = Random();
    String part(int len) => List.generate(
      len,
      (_) => rnd.nextInt(16),
    ).map((n) => n.toRadixString(16)).join();
    return '${part(8)}-${part(4)}-${part(4)}-${part(4)}-${part(12)}';
  }
}
