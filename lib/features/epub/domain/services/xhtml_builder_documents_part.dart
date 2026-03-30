part of 'xhtml_builder.dart';

String buildCoverXhtmlImpl(
  String title,
  String cssHref,
  String? coverImageHref,
) {
  final adjustedHref = coverImageHref;
  final img = (adjustedHref != null && adjustedHref.isNotEmpty)
      ? '<div style="text-align:center;"><img src="$adjustedHref" alt="cover" style="max-width:100%; height:auto;"/></div>'
      : '<div style="text-align:center; font-size: 2em;">${escapeImpl(title)}</div>';

  return '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<!DOCTYPE html>\n'
      '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
      '<head>\n'
      '<meta charset="UTF-8"/>\n'
      '<title>${escapeImpl(title)}</title>\n'
      '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
      '<style>body{margin:0;padding:0;display:flex;align-items:center;justify-content:center;height:100vh;}</style>\n'
      '</head>\n'
      '<body epub:type="cover" class="p-cover">\n'
      '$img\n'
      '</body>\n'
      '</html>';
}

String wrapChapterXhtmlImpl(
  String bookTitle,
  String chapterTitle,
  String cssHref,
  String htmlBody, {
  String? tocHref,
}) {
  final lower = htmlBody.toLowerCase();
  if (lower.contains('<html') && lower.contains('</html>')) {
    var normalized = normalizeCssImpl(htmlBody, cssHref);
    if (tocHref != null && tocHref.isNotEmpty) {
      normalized = linkFirstHeadingToTocImpl(normalized, tocHref, chapterTitle);
    }
    return normalized;
  }

  var body = htmlBody;
  if (tocHref != null && tocHref.isNotEmpty) {
    body = linkFirstHeadingToTocImpl(body, tocHref, chapterTitle);
  }

  return '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<!DOCTYPE html>\n'
      '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
      '<head>\n'
      '<meta charset="UTF-8"/>\n'
      '<title>${escapeImpl(bookTitle)}</title>\n'
      '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
      '</head>\n'
      '<body>\n'
      '$body\n'
      '</body>\n'
      '</html>';
}

String buildTitlePageXhtmlImpl(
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
      '<title>${escapeImpl(title)}</title>\n'
      '<link rel="stylesheet" type="text/css" href="$cssHref"/>\n'
      '</head>\n'
      '<body epub:type="titlepage">\n'
      '<section style="text-align:center; margin-top:20%;">\n'
      '<h1>${escapeImpl(title)}</h1>\n'
      '<p style="font-size:1.1em; margin-top:1em;">${escapeImpl(subtitle)}</p>\n'
      '<p style="margin-top:2em;"><a href="$tocHref">Table of Contents</a></p>\n'
      '</section>\n'
      '</body>\n'
      '</html>';
}

String buildTocPageXhtmlImpl(
  String title,
  List<NavItem> chapters,
  String cssHref,
) {
  final items = chapters
      .map((ch) => '<li><a href="${ch.href}">${escapeImpl(ch.title)}</a></li>')
      .join('\n');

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
      '<h1>${escapeImpl(title)}</h1>\n'
      '<ul style="list-style-type:none;">\n$items\n</ul>\n'
      '</nav>\n'
      '</body>\n'
      '</html>';
}

String buildNavXhtmlImpl(String title, List<NavItem> chapters) {
  final items = chapters
      .map((ch) => '<li><a href="${ch.href}">${escapeImpl(ch.title)}</a></li>')
      .join('\n');

  return '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<!DOCTYPE html>\n'
      '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">\n'
      '<head>\n'
      '<meta charset="UTF-8"/>\n'
      '<title>Navigation</title>\n'
      '</head>\n'
      '<body>\n'
      '<nav epub:type="toc" id="toc">\n'
      '<h1>${escapeImpl(title)}</h1>\n'
      '<ol>\n$items\n</ol>\n'
      '</nav>\n'
      '</body>\n'
      '</html>';
}

String buildNcxImpl(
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
        '<navLabel><text>${escapeImpl(ch.title)}</text></navLabel>\n'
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
      '<docTitle><text>${escapeImpl(title)}</text></docTitle>\n'
      '<docAuthor><text>${escapeImpl(author)}</text></docAuthor>\n'
      '<navMap>\n$navPoints\n</navMap>\n'
      '</ncx>';
}
