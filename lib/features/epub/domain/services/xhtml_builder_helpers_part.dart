part of 'xhtml_builder.dart';

String normalizeCssImpl(String html, String cssHref) {
  var cleaned = html.replaceAll(
    RegExp(
      r'''<link[^>]+rel=["'][^"']*stylesheet[^"']*["'][^>]*>\s*''',
      caseSensitive: false,
    ),
    '',
  );

  final headClose = RegExp(r'\s*</head>', caseSensitive: false);
  final linkTag = '<link rel="stylesheet" type="text/css" href="$cssHref"/>';
  if (headClose.hasMatch(cleaned)) {
    cleaned = cleaned.replaceFirst(headClose, '$linkTag\n</head>');
  } else {
    cleaned = '$linkTag\n$cleaned';
  }

  final htmlOpenTag = RegExp(r'<html\b[^>]*>', caseSensitive: false);
  final match = htmlOpenTag.firstMatch(cleaned);
  if (match != null) {
    var tag = match.group(0)!;
    tag = tag.replaceAll(
      RegExp(r'xml:lang\s*=\s*"[^"]*"', caseSensitive: false),
      'xml:lang="en"',
    );
    tag = tag.replaceAll(
      RegExp(r'\blang\s*=\s*"[^"]*"', caseSensitive: false),
      'lang="en"',
    );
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

String linkFirstHeadingToTocImpl(
  String html,
  String tocHref,
  String chapterTitle,
) {
  final heading = RegExp(
    r'<h1\b[^>]*>.*?</h1>',
    caseSensitive: false,
    dotAll: true,
  );
  final match = heading.firstMatch(html);
  final replacement =
      '<h1><a href="$tocHref">${escapeImpl(chapterTitle)}</a></h1>';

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

String relativeCssHrefImpl(String currentHref, String targetCssHref) {
  const slash = '/';
  final dirEnd = currentHref.lastIndexOf(slash);
  final fromDir = dirEnd >= 0 ? currentHref.substring(0, dirEnd) : '';
  if (fromDir.isEmpty) return targetCssHref;

  final depth = fromDir.split(slash).where((s) => s.isNotEmpty).length;
  final ups = List.filled(depth, '..').join(slash);
  return '$ups/$targetCssHref';
}

String? findSourceCoverHrefImpl(EpubBook sourceBook) {
  try {
    final htmlFiles = sourceBook.Content?.Html ?? {};
    if (htmlFiles.isEmpty) return null;

    final pkg = sourceBook.Schema?.Package;
    final manifestItems = pkg?.Manifest?.Items ?? [];
    final spineItems = pkg?.Spine?.Items ?? [];
    final idToHref = <String, String>{
      for (final item in manifestItems)
        if (item.Id != null && item.Href != null) item.Id!: item.Href!,
    };

    final orderedHrefs = <String>[];
    for (final item in spineItems) {
      final href = item.IdRef != null ? idToHref[item.IdRef!] : null;
      if (href != null && htmlFiles.containsKey(href)) {
        orderedHrefs.add(href);
      }
    }
    if (orderedHrefs.isEmpty) {
      orderedHrefs.addAll(htmlFiles.keys);
    }

    for (final href in orderedHrefs) {
      final file = htmlFiles[href];
      if (file == null) continue;
      final nameLower = (file.FileName ?? href).toLowerCase();
      final contentLower = (file.Content ?? '').toLowerCase();
      if (nameLower.contains('cover')) return href;
      if (contentLower.contains('epub:type="cover"')) return href;
      if (contentLower.contains('class="p-cover"')) return href;
    }
  } catch (_) {
    // Ignore malformed source books and return no cover href.
  }

  return null;
}

String? extractCoverImageHrefImpl(EpubBook sourceBook, String coverHref) {
  try {
    final htmlFiles = sourceBook.Content?.Html ?? {};
    final coverFile = htmlFiles[coverHref];
    if (coverFile == null) return null;

    final content = coverFile.Content ?? '';
    final imgRegex = RegExp(r'<img[^>]+src="([^"]+)"', caseSensitive: false);
    final match = imgRegex.firstMatch(content);
    if (match == null) return null;

    final imgSrc = match.group(1);
    if (imgSrc == null || imgSrc.isEmpty) return null;

    final coverDir = p.dirname(coverHref);
    return p.normalize(p.join(coverDir, imgSrc));
  } catch (_) {
    return null;
  }
}

String stripHtmlImpl(String html) {
  return html
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String guessMediaTypeImpl(String href) {
  final lower = href.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.svg')) return 'image/svg+xml';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  return 'application/octet-stream';
}

String escapeImpl(String s) {
  return s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

Future<String> getDefaultCssImpl() async {
  try {
    return await services.rootBundle.loadString('assets/book.css');
  } catch (_) {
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

/* Emphasis dots over the words. */
.em-sesame {
  -webkit-text-emphasis: filled dot;
  text-emphasis: filled dot;
}

.untranslated {
  color: #777;
}

/* The original under its translation, when it is exported with it. */
.original {
  color: #666;
  font-size: 0.9em;
  text-indent: 0;
  margin-bottom: 1em;
}
''';
  }
}
