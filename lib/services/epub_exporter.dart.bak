import 'dart:convert';
import 'dart:math';
import 'package:epubx/epubx.dart';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as path;

class EpubExporter {
  /// Build a minimal, valid EPUB from translated chapters.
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

    // epubx library expects ContentDirectoryPath to match container.xml
    // Setting to empty string to keep content at root
    final schema = EpubSchema()..ContentDirectoryPath = '';

    final pkg = EpubPackage()
      ..Metadata = EpubMetadata()
      ..Manifest = (EpubManifest()..Items = [])
      ..Spine = (EpubSpine()
        ..Items = []
        ..TableOfContents = 'ncx')
      ..Guide = (EpubGuide()..Items = [])
      ..Version = EpubVersion.Epub3;

    // Defensive: epubx writers expect these collections to be non-null.
    void ensurePackageDefaults() {
      pkg.Metadata ??= EpubMetadata();
      pkg.Manifest ??= EpubManifest();
      pkg.Manifest!.Items ??= [];
      pkg.Spine ??= EpubSpine();
      pkg.Spine!.Items ??= [];
      pkg.Spine!.TableOfContents ??= 'ncx';
      pkg.Guide ??= EpubGuide();
      pkg.Guide!.Items ??= [];
      pkg.Version ??= EpubVersion.Epub3;

      // Initialize common metadata lists to avoid null checks inside epubx writers.
      pkg.Metadata!.Titles ??= [];
      // Some versions of epubx use 'Languages' list for dc:language.
      try {
        // ignore: invalid_use_of_protected_member
        pkg.Metadata!.Languages ??= [];
      } catch (_) {}
      // Populate minimal metadata values.
      if (!(pkg.Metadata!.Titles!.contains(title))) {
        pkg.Metadata!.Titles!.add(title);
      }
      try {
        // ignore: invalid_use_of_protected_member
        if (!(pkg.Metadata!.Languages!.contains(language))) {
          pkg.Metadata!.Languages!.add(language);
        }
      } catch (_) {}
    }

    final content = EpubContent()
      ..Html = <String, EpubTextContentFile>{}
      ..AllFiles = <String, EpubContentFile>{};
    // Stylesheet href (placed under style/)
    const cssHref = 'style/book.css';

    // Cover page: prefer source cover HTML to preserve formatting; fallback to generated.
    String? sourceCoverHref;
    if (sourceBook?.Content?.Html != null) {
      sourceCoverHref = _findSourceCoverHref(sourceBook!);
    }
    if (sourceCoverHref != null &&
        sourceCoverHref.isNotEmpty &&
        sourceBook!.Content!.Html![sourceCoverHref] != null) {
      final cssHrefForCover = _relativeCssHref(sourceCoverHref, cssHref);
      final srcCoverFile = sourceBook.Content!.Html![sourceCoverHref]!;
      String coverContent = srcCoverFile.Content!;
      coverContent = _normalizeCss(coverContent, cssHrefForCover);
      content.AllFiles![sourceCoverHref] = EpubTextContentFile()
        ..FileName = sourceCoverHref
        ..Content = coverContent
        ..ContentMimeType = 'application/xhtml+xml';
      content.Html![sourceCoverHref] = content.AllFiles![sourceCoverHref]! as EpubTextContentFile;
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
      // Fallback: create a clean cover page with optional image
      const coverHref = 'xthml/cover.xhtml';
      final cssHrefForCover = _relativeCssHref(coverHref, cssHref);
      final coverHtml = _buildCoverXhtml(title, cssHrefForCover, coverImageHref);
      content.Html![coverHref] = EpubTextContentFile()
        ..FileName = coverHref
        ..Content = coverHtml
        ..ContentMimeType = 'application/xhtml+xml';
      content.AllFiles![coverHref] = EpubTextContentFile()
        ..FileName = coverHref
        ..Content = coverHtml
        ..ContentMimeType = 'application/xhtml+xml';
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'cover'
        ..Href = coverHref
        ..MediaType = 'application/xhtml+xml');
      pkg.Spine!.Items!.add(EpubSpineItemRef()
        ..IdRef = 'cover'
        ..IsLinear = true);
      pkg.Guide!.Items!.add(EpubGuideReference()
        ..Href = coverHref
        ..Title = 'Cover'
        ..Type = 'cover');
    }

    // If we have an explicit cover image, mark it for readers
    if (coverImageHref != null && coverImageHref.isNotEmpty) {
      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = 'cover-image'
        ..Href = coverImageHref
        ..MediaType = _guessMediaType(coverImageHref)
        ..Properties = 'cover-image');
    }

    // EPUB 3 navigation document
    const navHref = 'xthml/navigation.xhtml';
    final navHtml = _buildNavXhtml(title, chapters);
    content.AllFiles![navHref] = EpubTextContentFile()
      ..FileName = navHref
      ..Content = navHtml
      ..ContentMimeType = 'application/xhtml+xml';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'nav'
      ..Href = navHref
      ..MediaType = 'application/xhtml+xml'
      ..Properties = 'nav');

    // Chapters (manifest + spine) - already translated
    book.Chapters = [];
    for (var i = 0; i < chapters.length; i++) {
      final ch = chapters[i];
      final id = 'ch${i + 1}';

      // Use original filename if available, otherwise generate one
      // Place chapter files under xthml/ folder
      final baseName = (ch.originalFilename != null && ch.originalFilename!.isNotEmpty)
          ? path.basename(ch.originalFilename!)
          : 'chapter-${(i + 1).toString().padLeft(3, '0')}.xhtml';
      final href = path.posix.join('xthml', baseName);

      final cssHrefForChapter = _relativeCssHref(href, cssHref);
      final html = _wrapChapterXhtml(title, ch.title, cssHrefForChapter, ch.html);

      content.Html![href] = EpubTextContentFile()
        ..FileName = href
        ..Content = html
        ..ContentMimeType = 'application/xhtml+xml';
      content.AllFiles![href] = EpubTextContentFile()
        ..FileName = href
        ..Content = html
        ..ContentMimeType = 'application/xhtml+xml';

      pkg.Manifest!.Items!.add(EpubManifestItem()
        ..Id = id
        ..Href = href
        ..MediaType = 'application/xhtml+xml');

      pkg.Spine!.Items!.add(EpubSpineItemRef()
        ..IdRef = id
        ..IsLinear = true);

      final chapter = EpubChapter()
        ..Title = ch.title
        ..ContentFileName = href
        ..HtmlContent = html;
      book.Chapters!.add(chapter);
    }

    // Note: Front matter is now translated and included in the chapters list
    // No need to pull from source; it's already in the translated content.

    // Copy image files from source EPUB if available
    if (sourceBook != null && sourceBook.Content != null) {
      final sourceImages = sourceBook.Content!.Images;
      if (sourceImages != null && sourceImages.isNotEmpty) {
        content.Images ??= {};
        for (final entry in sourceImages.entries) {
          final imageFile = entry.value;
          content.Images![entry.key] = imageFile;
          content.AllFiles![entry.key] = imageFile;

          // Add to manifest
          String mediaType = 'image/jpeg';
          final ext = entry.key.toLowerCase();
          if (ext.endsWith('.png')) {
            mediaType = 'image/png';
          } else if (ext.endsWith('.gif')) {
            mediaType = 'image/gif';
          } else if (ext.endsWith('.svg')) {
            mediaType = 'image/svg+xml';
          } else if (ext.endsWith('.webp')) {
            mediaType = 'image/webp';
          }

          pkg.Manifest!.Items!.add(EpubManifestItem()
            ..Id = 'img_${entry.key.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}'
            ..Href = entry.key
            ..MediaType = mediaType);
        }
      }
      // Note: CSS is not copied from source; using custom CSS only
    }

    // Use the shared book.css so exported EPUB styling matches the app preview
    const cssContent = '''/* Default styles for translated EPUB */
body {
  font-family: Georgia, serif;
  line-height: 1.6;
  margin: 0;
  padding: 1em;
}

p {
  margin: 0;
  text-indent: 1em;
}

p:first-child {
  text-indent: 0;
}

nav {
  margin: 1em 0;
}

nav h1 {
  font-size: 1.25em;
  letter-spacing: 0.02em;
  margin-bottom: 0.75em;
  text-align: center;
}

nav ol {
  padding-inline-start: 1.5em;
  list-style-position: outside;
}

nav li {
  margin-bottom: 0.3em;
  padding-left: 0.25em;
}

nav a {
  text-decoration: none;
  color: inherit;
}

h1 {
  margin-top: 1.25em;
  margin-bottom: 1em;
  font-size: 1.9em;
  font-weight: 700;
  letter-spacing: 0.05em;
  text-transform: uppercase;
  text-align: center;
  line-height: 1.25;
}

h2, h3, h4, h5, h6 {
  margin-top: 0.8em;
  margin-bottom: 0.3em;
  font-weight: bold;
}

em, i {
  font-style: italic;
}

strong, b {
  font-weight: bold;
}

ul, ol {
  margin: 0.5em 0;
  padding-left: 2em;
}

li {
  margin-bottom: 0.3em;
}

blockquote {
  margin: 1em 2em;
  font-style: italic;
  border-left: 3px solid #ccc;
  padding-left: 1em;
}

hr {
  margin: 1em 0;
  border: none;
  border-top: 1px solid #ccc;
}

img {
  max-width: 100%;
  height: auto;
  display: block;
  margin: 1em 0;
}

.align-center {
  text-align: center;
}

.align-left {
  text-align: left;
}

.align-right {
  text-align: right;
}

.fit {
  max-width: 100%;
}
''';
    content.AllFiles![cssHref] = EpubTextContentFile()
      ..FileName = cssHref
      ..Content = cssContent
      ..ContentMimeType = 'text/css';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'css'
      ..Href = cssHref
      ..MediaType = 'text/css');

    // Legacy NCX for wider compatibility
    const ncxHref = 'toc.ncx';
    final ncxXml = _buildNcx(title, author, chapters);
    content.AllFiles![ncxHref] = EpubTextContentFile()
      ..FileName = ncxHref
      ..Content = ncxXml
      ..ContentMimeType = 'application/x-dtbncx+xml';
    pkg.Manifest!.Items!.add(EpubManifestItem()
      ..Id = 'ncx'
      ..Href = ncxHref
      ..MediaType = 'application/x-dtbncx+xml');

    ensurePackageDefaults();
    book.Schema = schema..Package = pkg;
    book.Content = content;

    // Build EPUB ZIP manually to avoid epubx writer bugs with container.xml
    return _buildEpubZip(book, content, pkg);
  }

  /// Build a proper EPUB ZIP archive with correct container.xml
  static List<int> _buildEpubZip(
      EpubBook book, EpubContent content, EpubPackage pkg) {
    final archive = Archive();

    // 1. mimetype (MUST be first, uncompressed)
    archive.addFile(ArchiveFile(
      'mimetype',
      utf8.encode('application/epub+zip').length,
      utf8.encode('application/epub+zip'),
    )..compress = false);

    // 2. META-INF/container.xml (points to content.opf at root)
    const containerXml = '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''';
    archive.addFile(ArchiveFile(
      'META-INF/container.xml',
      utf8.encode(containerXml).length,
      utf8.encode(containerXml),
    ));

    // 3. content.opf (package document)
    final opfXml = _buildContentOpf(book, pkg);
    archive.addFile(ArchiveFile(
      'content.opf',
      utf8.encode(opfXml).length,
      utf8.encode(opfXml),
    ));

    // 4. Add all content files from EpubContent
    if (content.AllFiles != null) {
      for (final entry in content.AllFiles!.entries) {
        final file = entry.value;
        List<int> bytes;

        if (file is EpubTextContentFile) {
          bytes = utf8.encode(file.Content ?? '');
        } else if (file is EpubByteContentFile) {
          bytes = file.Content ?? [];
        } else {
          continue; // Skip unknown types
        }

        archive.addFile(ArchiveFile(
          entry.key,
          bytes.length,
          bytes,
        ));
      }
    }

    // Encode archive to ZIP
    return ZipEncoder().encode(archive) ?? [];
  }

  /// Generate content.opf XML from EpubPackage
  static String _buildContentOpf(EpubBook book, EpubPackage pkg) {
    final uuid = _pseudoUuid();
    final title = _escape(book.Title ?? 'Untitled');
    final author = _escape(book.Author ?? 'Unknown');

    // Build manifest items
    final manifestItems = pkg.Manifest?.Items?.map((item) {
          final id = _escape(item.Id ?? '');
          final href = _escape(item.Href ?? '');
          final mediaType = _escape(item.MediaType ?? '');
          final props = item.Properties != null && item.Properties!.isNotEmpty
              ? ' properties="${_escape(item.Properties!)}"'
              : '';
          return '    <item id="$id" href="$href" media-type="$mediaType"$props/>';
        }).join('\n') ??
        '';

    // Build spine items
    final spineItems = pkg.Spine?.Items?.map((item) {
          final idRef = _escape(item.IdRef ?? '');
          return '    <itemref idref="$idRef"/>';
        }).join('\n') ??
        '';

    final tocId = pkg.Spine?.TableOfContents ?? 'ncx';

    return '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="book-id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="book-id">urn:uuid:$uuid</dc:identifier>
    <dc:title>$title</dc:title>
    <dc:creator>$author</dc:creator>
    <dc:language>en</dc:language>
    <meta property="dcterms:modified">${DateTime.now().toUtc().toIso8601String().split('.')[0]}Z</meta>
  </metadata>
  <manifest>
$manifestItems
  </manifest>
  <spine toc="$tocId">
$spineItems
  </spine>
</package>''';
  }

  /// Plain text export (UTF-8), simple headings per chapter.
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
        ..writeln(_stripHtml(ch.html))
        ..writeln('');
    }
    return utf8.encode(b.toString());
  }

  static String _buildCoverXhtml(
      String title, String cssHref, String? coverImageHref) {
    String? adjustedHref = coverImageHref;
    if (adjustedHref != null && adjustedHref.isNotEmpty) {
      // Cover is at root, images are at Images/ or root
      if (!adjustedHref.startsWith('http') &&
          !adjustedHref.startsWith('Images/')) {
        // Image path is already correct for root-level cover
      }
    }
    final img = (adjustedHref != null && adjustedHref.isNotEmpty)
        ? '<div style="text-align:center;"><img src="$adjustedHref" alt="cover" style="max-width:100%; height:auto;"/></div>'
        : '<div style="text-align:center; font-size: 2em;">${_escape(title)}</div>';
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE html>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
        '<head>\n'
        '<meta charset="UTF-8"/>\n'
        '<title>${_escape(title)}</title>\n'
        '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
        '<style>body{margin:0;padding:0;display:flex;align-items:center;justify-content:center;height:100vh;}</style>\n'
        '</head>\n'
        '<body epub:type="cover" class="p-cover">\n'
        '$img\n'
        '</body>\n'
        '</html>';
  }

  /// Find the source cover HTML href using spine order and common cover markers.
  static String? _findSourceCoverHref(EpubBook sourceBook) {
    try {
      final htmlFiles = sourceBook.Content?.Html ?? {};
      if (htmlFiles.isEmpty) return null;

      final pkg = sourceBook.Schema?.Package;
      final manifestItems = pkg?.Manifest?.Items ?? [];
      final spineItems = pkg?.Spine?.Items ?? [];
      final idToHref = <String, String>{
        for (final item in manifestItems)
          if (item.Id != null && item.Href != null) item.Id!: item.Href!
      };
      final orderedHrefs = <String>[];
      for (final item in spineItems) {
        final href = item.IdRef != null ? idToHref[item.IdRef!] : null;
        if (href != null && htmlFiles.containsKey(href)) orderedHrefs.add(href);
      }
      if (orderedHrefs.isEmpty) orderedHrefs.addAll(htmlFiles.keys);

      for (final href in orderedHrefs) {
        final file = htmlFiles[href];
        if (file == null) continue;
        final nameLower = (file.FileName ?? href).toLowerCase();
        final contentLower = (file.Content ?? '').toLowerCase();
        if (nameLower.contains('cover')) return href;
        if (contentLower.contains('epub:type="cover"')) return href;
        if (contentLower.contains('class="p-cover"')) return href;
      }
    } catch (_) {}
    return null;
  }

  static String _wrapChapterXhtml(
      String bookTitle, String chapterTitle, String cssHref, String htmlBody) {
    // If the translated content already includes a full HTML document, normalize CSS link then return.
    final lower = htmlBody.toLowerCase();
    if (lower.contains('<html') && lower.contains('</html>')) {
      return _normalizeCss(htmlBody, cssHref);
    }

    return '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<!DOCTYPE html>\n'
      '<html xmlns="http://www.idpf.org/2007/opf" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
      '<head>\n'
      '<meta charset="UTF-8"/>\n'
      '<title>${_escape(bookTitle)}</title>\n'
      '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
      '</head>\n'
      '<body>\n'
      '$htmlBody\n'
      '</body>\n'
      '</html>';
  }

  // Compute a POSIX-style relative href for CSS from the directory of currentHref
  static String _relativeCssHref(String currentHref, String targetCssHref) {
    const slash = '/';
    final dirEnd = currentHref.lastIndexOf(slash);
    final fromDir = dirEnd >= 0 ? currentHref.substring(0, dirEnd) : '';
    if (fromDir.isEmpty) return targetCssHref;
    final depth = fromDir.split(slash).where((s) => s.isNotEmpty).length;
    final ups = List.filled(depth, '..').join(slash);
    return '$ups/$targetCssHref';
  }

  static String _normalizeCss(String html, String cssHref) {
    // Remove existing stylesheet links and their surrounding whitespace to avoid mismatched filenames
    var cleaned = html.replaceAll(RegExp(r'<link[^>]+rel=["\"][^"\"]*stylesheet[^"\"]*["\"][^>]*>\s*', caseSensitive: false), '');
    // Insert our stylesheet before </head>, cleaning up excess whitespace
    final headClose = RegExp(r'\s*</head>', caseSensitive: false);
    final linkTag = '<link rel="stylesheet" type="text/css" href="$cssHref"/>';
    if (headClose.hasMatch(cleaned)) {
      cleaned = cleaned.replaceFirst(headClose, '$linkTag\n</head>');
    } else {
      cleaned = '$linkTag\n$cleaned';
    }

    // Normalize xml:lang/lang on <html> to English
    final htmlOpenTag = RegExp(r'<html\b[^>]*>', caseSensitive: false);
    final match = htmlOpenTag.firstMatch(cleaned);
    if (match != null) {
      var tag = match.group(0)!;
      tag = tag.replaceAll(RegExp(r'xml:lang\s*=\s*"[^"]*"', caseSensitive: false), 'xml:lang="en"');
      tag = tag.replaceAll(RegExp(r'\blang\s*=\s*"[^"]*"', caseSensitive: false), 'lang="en"');
      if (!RegExp(r'xml:lang\s*=', caseSensitive: false).hasMatch(tag)) {
        tag = tag.replaceFirst(RegExp(r'>\s*$'), ' xml:lang="en">');
      }
      if (!RegExp(r'\blang\s*=', caseSensitive: false).hasMatch(tag)) {
        tag = tag.replaceFirst(RegExp(r'>\s*$'), ' lang="en">');
      }
      cleaned = cleaned.replaceRange(match.start, match.end, tag);
    }
    return cleaned;
  }

  static String _buildNavXhtml(
      String title, List<TranslatedChapterLite> chapters) {
    final items = chapters.asMap().entries.map((e) {
      final i = e.key;
      final ch = e.value;
      final baseName = (ch.originalFilename != null && ch.originalFilename!.isNotEmpty)
          ? path.basename(ch.originalFilename!)
          : 'chapter-${(i + 1).toString().padLeft(3, '0')}.xhtml';
      final href = path.posix.join('xthml', baseName);
      return '<li><a href="$href">${_escape(ch.title)}</a></li>';
    }).join('\n');
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE html>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
        '<head>\n'
        '<meta charset="UTF-8"/>\n'
        '<title>Navigation</title>\n'
        '</head>\n'
        '<body>\n'
        '<nav epub:type="toc" id="toc">\n'
        '<h1>${_escape(title)}</h1>\n'
        '<ol>\n$items\n</ol>\n'
        '</nav>\n'
        '</body>\n'
        '</html>';
  }

  static String _buildNcx(
      String title, String author, List<TranslatedChapterLite> chapters) {
    final navPoints = chapters.asMap().entries.map((e) {
      final idx = e.key + 1;
      final ch = e.value;
      final id = 'navPoint-$idx';
      final baseName = (ch.originalFilename != null && ch.originalFilename!.isNotEmpty)
        ? path.basename(ch.originalFilename!)
        : 'chapter-${idx.toString().padLeft(3, '0')}.xhtml';
      final src = path.posix.join('xthml', baseName);
      return '<navPoint id="$id" playOrder="$idx">\n'
          '<navLabel><text>${_escape(ch.title)}</text></navLabel>\n'
          '<content src="$src"/>\n'
          '</navPoint>';
    }).join('\n');
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE ncx PUBLIC "-//NISO//DTD ncx 2005-1//EN" "http://www.daisy.org/z3986/2005/ncx-2005-1.dtd">\n'
        '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">\n'
        '<head>\n'
        '<meta name="dtb:uid" content="${_pseudoUuid()}"/>\n'
        '<meta name="dtb:depth" content="1"/>\n'
        '<meta name="dtb:totalPageCount" content="0"/>\n'
        '<meta name="dtb:maxPageNumber" content="0"/>\n'
        '</head>\n'
        '<docTitle><text>${_escape(title)}</text></docTitle>\n'
        '<docAuthor><text>${_escape(author)}</text></docAuthor>\n'
        '<navMap>\n$navPoints\n</navMap>\n'
        '</ncx>';
  }

  static String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _guessMediaType(String href) {
    final lower = href.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.svg')) return 'image/svg+xml';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    return 'application/octet-stream';
  }

  static String _escape(String s) {
    return s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  static String _pseudoUuid() {
    final rnd = Random();
    String part(int len) => List.generate(len, (_) => rnd.nextInt(16))
        .map((n) => n.toRadixString(16))
        .join();
    return '${part(8)}-${part(4)}-${part(4)}-${part(4)}-${part(12)}';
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
