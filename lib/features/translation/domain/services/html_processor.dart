import 'package:html/parser.dart' as html_parser;

/// HTML processing utilities for translation
class HtmlProcessor {
  /// Strip XML prolog and DOCTYPE declarations from HTML
  static String stripProlog(String html) {
    var cleaned = html;
    cleaned = cleaned.replaceAll(
      RegExp(r'<\?xml[^>]*\?>', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false),
      '',
    );
    return cleaned.trimLeft();
  }

  /// Ensure a newline follows closing </p> when it is immediately followed by non-whitespace
  static String ensureParagraphLineBreaks(String html) {
    return html.replaceAll(
      RegExp(r'</p>(?!\s)', caseSensitive: false),
      '</p>\n',
    );
  }

  /// Escape HTML special characters
  static String escape(String s) {
    return s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  /// Extract body content from HTML, or return full HTML if no body tags found
  static String extractBody(String html) {
    final bodyRegex = RegExp(
      r'<body[^>]*>([\s\S]*?)</body>',
      caseSensitive: false,
    );
    final match = bodyRegex.firstMatch(html);
    return match?.group(1) ?? html;
  }

  /// Ensure HTML has proper XHTML structure with title and CSS
  static String ensureXhtml(
    String html,
    String title, {
    String cssHref = 'style/book.css',
  }) {
    final lower = html.toLowerCase();
    final hasHtmlTag = lower.contains('<html') && lower.contains('</html>');

    if (hasHtmlTag) {
      return updateTitleAndCss(html, title, cssHref: cssHref);
    }

    // No HTML structure; wrap with template
    return '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
        '<head>\n'
        '<meta charset="UTF-8"/>\n'
        '<title>${escape(title)}</title>\n'
        '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
        '</head>\n'
        '<body>\n'
        '$html\n'
        '</body>\n'
        '</html>';
  }

  /// Update title and CSS link in existing HTML
  static String updateTitleAndCss(
    String html,
    String title, {
    String cssHref = 'style/book.css',
  }) {
    var updated = html;

    // Update <title> tag if it exists
    final titleRegex = RegExp(
      r'<title\b[^>]*/>|<title\b[^>]*>[^<]*</title>',
      caseSensitive: false,
    );
    if (titleRegex.hasMatch(updated)) {
      updated = updated.replaceFirst(
        titleRegex,
        '<title>${escape(title)}</title>',
      );
    } else {
      // Insert title in <head> or after <html>
      final headRegex = RegExp(r'<head[^>]*>', caseSensitive: false);
      final htmlRegex = RegExp(r'<html[^>]*>', caseSensitive: false);

      if (headRegex.hasMatch(updated)) {
        final headMatch = headRegex.firstMatch(updated)!;
        final insertPos = headMatch.end;
        updated =
            '${updated.substring(0, insertPos)}\n<title>${escape(title)}</title>${updated.substring(insertPos)}';
      } else if (htmlRegex.hasMatch(updated)) {
        final htmlMatch = htmlRegex.firstMatch(updated)!;
        final insertPos = htmlMatch.end;
        updated =
            '${updated.substring(0, insertPos)}\n<head>\n<title>${escape(title)}</title>\n</head>${updated.substring(insertPos)}';
      }
    }

    // Remove all existing stylesheet links
    final linkPattern = RegExp(
      r'<link[^>]*rel\s*=\s*["'
      "'"
      r']?stylesheet[^>]*>\s*',
      caseSensitive: false,
    );
    updated = updated.replaceAll(linkPattern, '');

    // Insert our stylesheet before </head>
    final headCloseRegex = RegExp(r'\s*</head>', caseSensitive: false);
    if (headCloseRegex.hasMatch(updated)) {
      updated = updated.replaceFirst(
        headCloseRegex,
        '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n</head>',
      );
    }

    // Normalize language attributes to English
    updated = normalizeLanguageAttributes(updated);

    return updated;
  }

  /// Normalize HTML lang attributes to English
  static String normalizeLanguageAttributes(String html) {
    var updated = html;
    final htmlOpenTag = RegExp(r'<html\b[^>]*>', caseSensitive: false);
    final match = htmlOpenTag.firstMatch(updated);

    if (match != null) {
      var tag = match.group(0)!;

      // Replace existing xml:lang and lang values
      tag = tag.replaceAll(
        RegExp(r'xml:lang\s*=\s*"[^"]*"', caseSensitive: false),
        'xml:lang="en"',
      );
      tag = tag.replaceAll(
        RegExp(r'\blang\s*=\s*"[^"]*"', caseSensitive: false),
        'lang="en"',
      );

      // Add if missing
      if (!RegExp(r'xml:lang\s*=', caseSensitive: false).hasMatch(tag)) {
        tag = tag.replaceFirst(RegExp(r'>\s*$'), ' xml:lang="en">');
      }
      if (!RegExp(r'\blang\s*=', caseSensitive: false).hasMatch(tag)) {
        tag = tag.replaceFirst(RegExp(r'>\s*$'), ' lang="en">');
      }

      updated = updated.replaceRange(match.start, match.end, tag);
    }

    return updated;
  }

  // XHTML void elements that must be self-closed (e.g. <br/> not <br>)
  static const _xhtmlVoidElements = {
    'area',
    'base',
    'br',
    'col',
    'embed',
    'hr',
    'img',
    'input',
    'link',
    'meta',
    'param',
    'source',
    'track',
    'wbr',
  };

  /// Convert HTML5-serialised void elements to XHTML self-closing form.
  /// html package's outerHtml emits <br>, <img ...>, etc.; EPUB needs <br/>, <img .../>
  static String _selfCloseVoidElements(String html) {
    final pattern = RegExp(
      r'<(' + _xhtmlVoidElements.join('|') + r')(\s[^>]*)?>',
      caseSensitive: false,
    );
    return html.replaceAllMapped(pattern, (m) {
      final tag = m.group(1)!;
      final attrs = (m.group(2) ?? '').trimRight();
      if (attrs.endsWith('/')) return m.group(0)!; // already self-closed
      return '<$tag$attrs/>';
    });
  }

  /// Repair malformed HTML fragment using the html5 parser.
  /// Fixes unclosed tags, stray attribute text, and other structural issues.
  /// Output is normalised to XHTML (void elements self-closed).
  static String repairBodyContent(String html) {
    try {
      var preprocessed = html;

      // Remove orphaned attribute fragments that appear outside tags.
      // e.g., class="main align-center"> on its own line (AI drops the opening <tag)
      preprocessed = preprocessed.replaceAll(
        RegExp(
          r'^[ \t]*(?:[\w:.-]+\s*=\s*(?:"[^"]*"|'
          "'[^']*'"
          r')\s*)+>[ \t]*$',
          multiLine: true,
        ),
        '',
      );

      // Remove lines that are nothing but a bare > (leftover closing angle bracket)
      preprocessed = preprocessed.replaceAll(
        RegExp(r'^[ \t]*>[ \t]*$', multiLine: true),
        '',
      );

      final fragment = html_parser.parseFragment(preprocessed);
      // html package serialises to HTML5; convert void elements to XHTML self-closing form
      // and write its non-breaking spaces as XML knows them: XHTML has no &nbsp;.
      return _selfCloseVoidElements(
        fragment.outerHtml,
      ).replaceAll('&nbsp;', '&#160;');
    } catch (_) {
      return html;
    }
  }

  /// Repair garbled image placeholders produced by AI: {{:N}} → {{IMG:N}}
  static String repairImagePlaceholders(String html) {
    var repaired = html.replaceAllMapped(
      RegExp(r'\{\{:(\d+)\}\}'),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    repaired = repaired.replaceAllMapped(
      RegExp(r'\{\{IMG\s*(\d+)\}\}', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    repaired = repaired.replaceAllMapped(
      RegExp(r'\{\{\s*IMG\s*:\s*(\d+)\s*\}\}', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    repaired = repaired.replaceAllMapped(
      RegExp(r'\{\{\s*IMG\s*:\s*(\d+)\s*n(?=\s|$)', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    repaired = repaired.replaceAllMapped(
      RegExp(r'\{\{\s*IMG\s*:\s*(\d+)(?=\s|$)', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    // Single opening brace: {IMG:N}} → {{IMG:N}}
    repaired = repaired.replaceAllMapped(
      RegExp(r'(?<!\{)\{IMG:(\d+)\}\}', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    // No opening braces: IMG:N}} → {{IMG:N}}
    repaired = repaired.replaceAllMapped(
      RegExp(r'(?<!\{)\bIMG:(\d+)\}\}', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    // Missing closing braces: {{IMG:N} or IMG:N} → {{IMG:N}}
    repaired = repaired.replaceAllMapped(
      RegExp(r'\{\{IMG:(\d+)\}(?!\})', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    // Bare token no braces at all: IMG:N → {{IMG:N}}
    repaired = repaired.replaceAllMapped(
      RegExp(r'(?<!\{)(?<!:)\bIMG:(\d+)\b(?!\})', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    return repaired;
  }

  /// Strip HTML tags from text
  static String stripHtmlTags(String html) {
    return html.replaceAll(RegExp(r'<[^>]*>'), '');
  }

  /// Check if HTML content contains only images and no meaningful text.
  ///
  /// Recognises both `<img>` tags and `{{IMG:N}}` placeholder tokens so the
  /// check is correct before *and* after image substitution.
  static bool isImageOnlyContent(String html) {
    // Remove <img> tags.
    var withoutImages = html.replaceAll(
      RegExp(r'<img[^>]*/?>', caseSensitive: false),
      '',
    );
    // Remove {{IMG:N}} placeholder tokens.
    withoutImages = withoutImages.replaceAll(RegExp(r'\{\{IMG:\d+\}\}'), '');
    // Strip remaining HTML tags.
    final textOnly = stripHtmlTags(withoutImages);
    return textOnly.trim().isEmpty;
  }

  /// Split HTML into prefix (before body), body content, and suffix (after body)
  static Map<String, String> splitHtml(String html) {
    final bodyStartRegex = RegExp(r'<body[^>]*>', caseSensitive: false);
    final bodyEndRegex = RegExp(r'</body>', caseSensitive: false);

    final startMatch = bodyStartRegex.firstMatch(html);
    final endMatch = bodyEndRegex.firstMatch(html);

    if (startMatch != null && endMatch != null) {
      final prefix = html.substring(0, startMatch.end);
      final body = html.substring(startMatch.end, endMatch.start);
      final suffix = html.substring(endMatch.start);
      return {'prefix': prefix, 'body': body, 'suffix': suffix};
    }

    // No body tags found, return entire content as body
    return {'prefix': '', 'body': html, 'suffix': ''};
  }

  /// Merge translated HTML with chapter structure, preserving formatting
  static String mergeTranslatedHtml({
    required String htmlPrefix,
    required String htmlSuffix,
    required String translatedBody,
    required String bookTitle,
    String? translatedChapterTitle,
    required String pageType,
  }) {
    final sanitized = stripProlog(translatedBody);

    // Extract body if translation includes full HTML
    String body = extractBody(sanitized);

    // SVG/image-heavy fixed-layout pages are fragile under HTML5 repair.
    // Keep the original XML-ish markup intact for e-readers.
    final hasSvgMarkup = RegExp(
      r'<svg\b|<image\b|xlink:href\s*=|<foreignObject\b',
      caseSensitive: false,
    ).hasMatch(body);

    if (!hasSvgMarkup) {
      // Repair malformed HTML from AI output
      body = repairBodyContent(body);

      // Ensure paragraph line breaks
      body = ensureParagraphLineBreaks(body);
    }

    // Inject translated title for chapters (not front matter)
    if (translatedChapterTitle != null &&
        translatedChapterTitle.isNotEmpty &&
        pageType == 'chapter' &&
        !isImageOnlyContent(body)) {
      body = '<h1>${escape(translatedChapterTitle)}</h1>\n$body';
    }

    final merged = '$htmlPrefix$body$htmlSuffix';
    return ensureXhtml(merged, bookTitle);
  }
}
