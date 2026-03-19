import 'package:epubx/epubx.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/services.dart' as services;

/// Builds XHTML content for EPUB files
class XhtmlBuilder {
  /// Build cover page XHTML
  static String buildCoverXhtml(
    String title,
    String cssHref,
    String? coverImageHref,
  ) {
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
        : '<div style="text-align:center; font-size: 2em;">${escape(title)}</div>';
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE html>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
        '<head>\n'
        '<meta charset="UTF-8"/>\n'
        '<title>${escape(title)}</title>\n'
        '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
        '<style>body{margin:0;padding:0;display:flex;align-items:center;justify-content:center;height:100vh;}</style>\n'
        '</head>\n'
        '<body epub:type="cover" class="p-cover">\n'
        '$img\n'
        '</body>\n'
        '</html>';
  }

  /// Wrap chapter content in XHTML structure
  static String wrapChapterXhtml(
    String bookTitle,
    String chapterTitle,
    String cssHref,
    String htmlBody,
    {String? tocHref}
  ) {
    // If the translated content already includes a full HTML document, normalize CSS link then return.
    final lower = htmlBody.toLowerCase();
    if (lower.contains('<html') && lower.contains('</html>')) {
      var normalized = normalizeCss(htmlBody, cssHref);
      if (tocHref != null && tocHref.isNotEmpty) {
        normalized = _linkFirstHeadingToToc(normalized, tocHref, chapterTitle);
      }
      return normalized;
    }

    var body = htmlBody;
    if (tocHref != null && tocHref.isNotEmpty) {
      body = _linkFirstHeadingToToc(body, tocHref, chapterTitle);
    }

    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE html>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
        '<head>\n'
        '<meta charset="UTF-8"/>\n'
        '<title>${escape(bookTitle)}</title>\n'
        '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
        '</head>\n'
        '<body>\n'
        '$body\n'
        '</body>\n'
        '</html>';
  }

  /// Build a generated title page with subtitle and TOC link.
  static String buildTitlePageXhtml(
    String title,
    String subtitle,
    String cssHref,
    String tocHref,
  ) {
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE html>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
        '<head>\n'
        '<meta charset="UTF-8"/>\n'
        '<title>${escape(title)}</title>\n'
        '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
        '</head>\n'
        '<body epub:type="titlepage">\n'
        '<section style="text-align:center; margin-top:20%;">\n'
        '<h1>${escape(title)}</h1>\n'
        '<p style="font-size:1.1em; margin-top:1em;">${escape(subtitle)}</p>\n'
        '<p style="margin-top:2em;"><a href="$tocHref">Table of Contents</a></p>\n'
        '</section>\n'
        '</body>\n'
        '</html>';
  }

  /// Build a visible table-of-contents page.
  static String buildTocPageXhtml(
    String title,
    List<NavItem> chapters,
    String cssHref,
  ) {
    final items = chapters.map((ch) {
      return '<li><a href="${ch.href}">${escape(ch.title)}</a></li>';
    }).join('\n');

    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE html>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
        '<head>\n'
        '<meta charset="UTF-8"/>\n'
        '<title>Table of Contents</title>\n'
        '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
        '</head>\n'
        '<body>\n'
        '<nav epub:type="toc" id="toc">\n'
        '<h1>${escape(title)}</h1>\n'
        '<ul style="list-style-type:none;">\n$items\n</ul>\n'
        '</nav>\n'
        '</body>\n'
        '</html>';
  }

  /// Build navigation XHTML document
  static String buildNavXhtml(String title, List<NavItem> chapters) {
    final items = chapters.map((ch) {
      return '<li><a href="${ch.href}">${escape(ch.title)}</a></li>';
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
        '<h1>${escape(title)}</h1>\n'
        '<ol>\n$items\n</ol>\n'
        '</nav>\n'
        '</body>\n'
        '</html>';
  }

  /// Build NCX for legacy compatibility
  static String buildNcx(
    String title,
    String author,
    List<NavItem> chapters,
    String uuid,
  ) {
    final navPoints = chapters.asMap().entries.map((e) {
      final idx = e.key + 1;
      final ch = e.value;
      final id = 'navPoint-$idx';
      return '<navPoint id="$id" playOrder="$idx">\n'
          '<navLabel><text>${escape(ch.title)}</text></navLabel>\n'
          '<content src="${ch.href}"/>\n'
          '</navPoint>';
    }).join('\n');
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<!DOCTYPE ncx PUBLIC "-//NISO//DTD ncx 2005-1//EN" "http://www.daisy.org/z3986/2005/ncx-2005-1.dtd">\n'
        '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">\n'
        '<head>\n'
        '<meta name="dtb:uid" content="$uuid"/>\n'
        '<meta name="dtb:depth" content="1"/>\n'
        '<meta name="dtb:totalPageCount" content="0"/>\n'
        '<meta name="dtb:maxPageNumber" content="0"/>\n'
        '</head>\n'
        '<docTitle><text>${escape(title)}</text></docTitle>\n'
        '<docAuthor><text>${escape(author)}</text></docAuthor>\n'
        '<navMap>\n$navPoints\n</navMap>\n'
        '</ncx>';
  }

  /// Normalize CSS link and language in existing HTML
  static String normalizeCss(String html, String cssHref) {
    // Remove existing stylesheet links and their surrounding whitespace to avoid mismatched filenames
    var cleaned = html.replaceAll(
        RegExp(
            r'<link[^>]+rel=["'
            "'"
            r'][^"'
            "'"
            r']*stylesheet[^"'
            "'"
            r']*["'
            "'"
            r'][^>]*>\s*',
            caseSensitive: false),
        '');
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
      tag = tag.replaceAll(
          RegExp(r'xml:lang\s*=\s*"[^"]*"', caseSensitive: false),
          'xml:lang="en"');
      tag = tag.replaceAll(
          RegExp(r'\blang\s*=\s*"[^"]*"', caseSensitive: false), 'lang="en"');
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

  static String _linkFirstHeadingToToc(
    String html,
    String tocHref,
    String chapterTitle,
  ) {
    final heading = RegExp(r'<h1\b[^>]*>.*?</h1>', caseSensitive: false, dotAll: true);
    final match = heading.firstMatch(html);

    final replacement = '<h1><a href="$tocHref">${escape(chapterTitle)}</a></h1>';

    if (match != null) {
      return html.replaceRange(match.start, match.end, replacement);
    }

    final bodyOpen = RegExp(r'<body\b[^>]*>', caseSensitive: false);
    final bodyMatch = bodyOpen.firstMatch(html);
    if (bodyMatch != null) {
      final insertAt = bodyMatch.end;
      return html.replaceRange(insertAt, insertAt, '\n$replacement\n');
    }

    return '$replacement\n$html';
  }

  /// Compute a POSIX-style relative href for CSS from the directory of currentHref
  static String relativeCssHref(String currentHref, String targetCssHref) {
    const slash = '/';
    final dirEnd = currentHref.lastIndexOf(slash);
    final fromDir = dirEnd >= 0 ? currentHref.substring(0, dirEnd) : '';
    if (fromDir.isEmpty) return targetCssHref;
    final depth = fromDir.split(slash).where((s) => s.isNotEmpty).length;
    final ups = List.filled(depth, '..').join(slash);
    return '$ups/$targetCssHref';
  }

  /// Find the source cover HTML href using spine order and common cover markers
  static String? findSourceCoverHref(EpubBook sourceBook) {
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

  /// Extract cover image href from cover HTML content
  static String? extractCoverImageHref(EpubBook sourceBook, String coverHref) {
    try {
      final htmlFiles = sourceBook.Content?.Html ?? {};
      final coverFile = htmlFiles[coverHref];
      if (coverFile == null) return null;

      final content = coverFile.Content ?? '';
      // Look for img src in the cover content
      final imgRegex = RegExp(r'<img[^>]+src="([^"]+)"', caseSensitive: false);
      final match = imgRegex.firstMatch(content);
      if (match != null) {
        final imgSrc = match.group(1);
        if (imgSrc != null && imgSrc.isNotEmpty) {
          // Resolve relative path if needed
          final coverDir = p.dirname(coverHref);
          final resolvedHref = p.normalize(p.join(coverDir, imgSrc));
          return resolvedHref;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Strip HTML tags from text
  static String stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Guess media type from file extension
  static String guessMediaType(String href) {
    final lower = href.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.svg')) return 'image/svg+xml';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    return 'application/octet-stream';
  }

  /// Escape XML special characters
  static String escape(String s) {
    return s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  /// Get default CSS content
  static Future<String> getDefaultCss() async {
    try {
      return await services.rootBundle.loadString('assets/book.css');
    } catch (e) {
      // Fallback to hardcoded CSS if asset not found
      return '''/* Default styles for translated EPUB */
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
    }
  }
}

/// Navigation item for TOC
class NavItem {
  final String title;
  final String href;

  const NavItem({required this.title, required this.href});
}
