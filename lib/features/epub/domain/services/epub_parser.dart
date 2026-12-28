import 'package:epubx/epubx.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import '../../../../core/utils/escaped_path.dart';
import '../../../translation/data/models/translatable_chapter.dart';

/// EPUB parser for extracting chapters and content
class EpubParser {
  final EpubBook book;

  EpubParser({required this.book});

  /// The chapters' titles by their files, from the EPUB's contents page or,
  /// for the ones that has none of, the table of contents of an EPUB 2.
  Map<String, String> extractTocTitles() {
    final titles = _navTitles();
    void add(List<EpubNavigationPoint>? points) {
      for (final point in points ?? const <EpubNavigationPoint>[]) {
        final href = (point.Content?.Source ?? '').split('#').first;
        final title = (point.NavigationLabels?.firstOrNull?.Text ?? '').trim();
        if (href.isNotEmpty && title.isNotEmpty) {
          // A chapter's own entry comes before those of the parts inside it.
          for (final name in {href, unescapedPath(href)}) {
            titles.putIfAbsent(name, () => title);
          }
        }
        add(point.ChildNavigationPoints);
      }
    }

    add(book.Schema?.Navigation?.NavMap?.Points);
    return titles;
  }

  Map<String, String> _navTitles() {
    final tocTitles = <String, String>{};
    try {
      final pkg = book.Schema?.Package;
      final manifestItems = pkg?.Manifest?.Items ?? [];

      // Find the nav item
      final navItems = manifestItems.where(
        (item) =>
            item.MediaType == 'application/xhtml+xml' &&
            (item.Properties ?? '').split(' ').contains('nav'),
      );

      if (navItems.isEmpty) return tocTitles;
      final navItem = navItems.first;

      final navFile = book.Content?.Html?[navItem.Href];
      if (navFile == null) return tocTitles;

      final navContent = navFile.Content ?? '';
      final navDir = p.dirname(navItem.Href!);

      // Only the table of contents: the same file often lists landmarks
      // and the printed book's pages too, with links into the chapters.
      final toc = _tocNav.firstMatch(navContent)?.group(1) ?? navContent;
      for (final match in _link.allMatches(toc)) {
        final href = match.group(1)!.split('#').first;
        final title = _plainText(match.group(2)!);
        if (href.isEmpty || title.isEmpty) continue;
        // A chapter's own entry comes before those of the parts inside it.
        final resolvedHref = p.normalize(p.join(navDir, href));
        for (final name in {
          href,
          resolvedHref,
          p.normalize(href),
          unescapedPath(resolvedHref),
        }) {
          tocTitles.putIfAbsent(name, () => title);
        }
      }
    } catch (e) {
      // Ignore errors
    }
    return tocTitles;
  }

  static final _tocNav = RegExp(
    r'''<nav\b[^>]*\bepub:type\s*=\s*["'](?:[^"']*\s)?toc(?:\s[^"']*)?["'][^>]*>([\s\S]*?)</nav\s*>''',
    caseSensitive: false,
  );

  static final _link = RegExp(
    r'''<a\b[^>]*?\bhref\s*=\s*["']([^"']+)["'][^>]*>([\s\S]*?)</a\s*>''',
    caseSensitive: false,
  );

  /// The text of [html] as a reader sees it, without tags and with its
  /// entities (`&amp;`) read.
  static String _plainText(String html) =>
      (html_parser.parseFragment(html).text ?? '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

  /// Extract chapters from EPUB in spine order
  Future<List<TranslatableChapter>> extractChapters() async {
    final chapters = <TranslatableChapter>[];
    final tocTitles = extractTocTitles();

    // Get all HTML files in spine order
    final htmlFiles = book.Content?.Html ?? {};
    final pkg = book.Schema?.Package;
    final manifestItems = pkg?.Manifest?.Items ?? [];
    final spineItems = pkg?.Spine?.Items ?? [];

    // Build ID-to-Href map
    final idToHref = <String, String>{
      for (final item in manifestItems)
        if (item.Id != null && item.Href != null) item.Id!: item.Href!,
    };

    // Get spine order
    final spineHrefs = <String>[];
    for (final item in spineItems) {
      final href = item.IdRef != null ? idToHref[item.IdRef!] : null;
      if (href != null && htmlFiles.containsKey(href)) {
        spineHrefs.add(href);
      }
    }

    // If spine is empty, use all HTML files
    if (spineHrefs.isEmpty) {
      spineHrefs.addAll(htmlFiles.keys);
    }

    // Get front matter hrefs to exclude
    final frontMatterHrefs = findFrontMatterHrefs();
    final coverHref = findCoverHref();
    if (coverHref != null) {
      frontMatterHrefs.add(coverHref);
    }

    int chapterIndex = 0;

    for (final href in spineHrefs) {
      // Skip front matter pages
      if (frontMatterHrefs.contains(href)) continue;

      final file = htmlFiles[href];
      if (file == null) continue;

      final rawHtml = file.Content ?? '';
      final split = splitHtml(rawHtml);
      String htmlContent = split['body'] ?? rawHtml;
      if (htmlContent.isEmpty) continue;

      // Replace images with placeholders
      final imageRefs = <String>[];
      htmlContent = placeImages(htmlContent, imageRefs);

      // Extract title from TOC
      String? title =
          tocTitles[href] ??
          tocTitles[p.normalize(href)] ??
          tocTitles[file.FileName];

      if (title == null || title.isEmpty) {
        title = '';
      }

      // Remove title from content to avoid duplication
      if (title.isNotEmpty) {
        htmlContent = removeTitleFromContent(htmlContent, title);
      }

      chapters.add(
        TranslatableChapter(
          id: 'ch_${chapterIndex.toString().padLeft(3, '0')}',
          title: title,
          htmlContent: htmlContent,
          htmlPrefix: split['prefix'] ?? '',
          htmlSuffix: split['suffix'] ?? '',
          imageRefs: imageRefs,
          originalFilename: file.FileName,
          pageType: 'chapter',
          sourceHref: href,
        ),
      );

      chapterIndex++;
    }

    return chapters;
  }

  static final _picture = RegExp(
    r'<svg\b[^>]*>(?:(?!</svg>)[\s\S])*?<image\b[^>]*?'
    r'''\b(?:xlink:)?href\s*=\s*["']([^"']+)["'][\s\S]*?</svg\s*>'''
    r'''|<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["'][^>]*>''',
    caseSensitive: false,
  );

  /// [html] with an `{{IMG:N}}` placeholder for each picture, whose
  /// address goes to [refs]: an `img`, or a picture drawn in an `svg`, as
  /// many books do for full-page illustrations.
  static String placeImages(String html, List<String> refs) =>
      html.replaceAllMapped(_picture, (match) {
        refs.add(match.group(1) ?? match.group(2)!);
        return '{{IMG:${refs.length - 1}}}';
      });

  /// Extract front matter pages (TOC, copyright, etc.)
  Future<List<TranslatableChapter>> extractFrontMatter() async {
    final frontMatterPages = <TranslatableChapter>[];
    final frontHrefs = findFrontMatterHrefs();

    final htmlFiles = book.Content?.Html ?? {};
    int frontIndex = 0;

    for (final href in frontHrefs) {
      final file = htmlFiles[href];
      if (file == null) continue;

      final rawHtml = file.Content ?? '';
      final visibleLength = calculateVisibleTextLength(rawHtml);

      if (visibleLength < 50) continue;

      final split = splitHtml(rawHtml);
      String htmlContent = split['body'] ?? rawHtml;

      // Skip if it's a cover page
      final contentLower = htmlContent.toLowerCase();
      if (contentLower.contains('epub:type="cover"') ||
          contentLower.contains('epub:type="titlepage"')) {
        continue;
      }

      // Replace images with placeholders
      final imageRefs = <String>[];
      htmlContent = placeImages(htmlContent, imageRefs);

      frontMatterPages.add(
        TranslatableChapter(
          id: 'front_${frontIndex.toString().padLeft(3, '0')}',
          title: 'Front Matter ${frontIndex + 1}',
          htmlContent: htmlContent,
          htmlPrefix: split['prefix'] ?? '',
          htmlSuffix: split['suffix'] ?? '',
          imageRefs: imageRefs,
          originalFilename: file.FileName,
          pageType: 'frontmatter',
          sourceHref: href,
        ),
      );

      frontIndex++;
    }

    return frontMatterPages;
  }

  /// The pages before the text that hold none of it: contents, copyright,
  /// title and cover pages. The app makes its own of these. A foreword or a
  /// prologue is text, and is read and translated like a chapter.
  Set<String> findFrontMatterHrefs() {
    try {
      final pkg = book.Schema?.Package;
      final manifestItems = pkg?.Manifest?.Items ?? [];
      final spineItems = pkg?.Spine?.Items ?? [];

      final idToHref = <String, String>{
        for (final item in manifestItems)
          if (item.Id != null && item.Href != null) item.Id!: item.Href!,
      };

      final frontHrefs = <String>{};
      final htmlFiles = book.Content?.Html ?? {};

      for (final spineItem in spineItems) {
        final href = spineItem.IdRef != null
            ? idToHref[spineItem.IdRef!]
            : null;
        if (href == null || !htmlFiles.containsKey(href)) continue;

        final file = htmlFiles[href];
        if (file == null) continue;

        final rawHtml = file.Content ?? '';
        final contentLower = rawHtml.toLowerCase();

        // Told by epub:type attributes or content patterns
        final isFrontMatter =
            contentLower.contains('epub:type="toc"') ||
            contentLower.contains('epub:type="copyright-page"') ||
            contentLower.contains('epub:type="titlepage"') ||
            contentLower.contains('epub:type="cover"') ||
            // More restrictive fallback: only very short content that looks like TOC
            (contentLower.contains('table of contents') &&
                contentLower.contains('<h1') &&
                rawHtml.length < 5000);

        if (isFrontMatter) {
          frontHrefs.add(href);
        }
      }

      return frontHrefs;
    } catch (_) {
      return {};
    }
  }

  /// Find cover page href
  String? findCoverHref() {
    try {
      final pkg = book.Schema?.Package;
      final manifestItems = pkg?.Manifest?.Items ?? [];
      final spineItems = pkg?.Spine?.Items ?? [];

      final idToHref = <String, String>{
        for (final item in manifestItems)
          if (item.Id != null && item.Href != null) item.Id!: item.Href!,
      };

      // Check first spine item
      if (spineItems.isNotEmpty) {
        final firstItem = spineItems.first;
        final href = firstItem.IdRef != null
            ? idToHref[firstItem.IdRef!]
            : null;
        if (href != null) {
          final file = book.Content?.Html?[href];
          if (file != null) {
            final content = file.Content ?? '';
            if (content.toLowerCase().contains('epub:type="cover"')) {
              return href;
            }
          }
        }
      }

      // Look for cover in guide
      final guideItems = pkg?.Guide?.Items ?? [];
      for (final item in guideItems) {
        if (item.Type == 'cover' && item.Href != null) {
          return item.Href;
        }
      }

      return null;
    } catch (_) {
      return null;
    }
  }

  /// Split HTML into prefix, body, and suffix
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

    return {'prefix': '', 'body': html, 'suffix': ''};
  }

  /// Strip HTML tags from text
  static String stripHtmlTags(String html) {
    return html.replaceAll(RegExp(r'<[^>]*>'), '').trim();
  }

  /// Calculate visible text length
  static int calculateVisibleTextLength(String html) {
    final stripped = html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return stripped.length;
  }

  /// Remove title from content to avoid duplication
  static String removeTitleFromContent(String htmlContent, String title) {
    final titleWords = title
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        // The page writes some characters as entities.
        .map((w) => RegExp.escape(w).replaceAll('&', '(?:&amp;|&#38;|&)'))
        .join(r'\s+');

    final patterns = [
      RegExp(
        r'<h[1-6][^>]*>\s*' + titleWords + r'\s*</h[1-6]>',
        caseSensitive: false,
      ),
      RegExp(r'<p[^>]*>\s*' + titleWords + r'\s*</p>', caseSensitive: false),
      RegExp(
        r'<div[^>]*>\s*' + titleWords + r'\s*</div>',
        caseSensitive: false,
      ),
      RegExp(
        r'<span[^>]*>\s*' + titleWords + r'\s*</span>',
        caseSensitive: false,
      ),
      RegExp(
        r'<strong[^>]*>\s*' + titleWords + r'\s*</strong>',
        caseSensitive: false,
      ),
      RegExp(r'<b[^>]*>\s*' + titleWords + r'\s*</b>', caseSensitive: false),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(htmlContent);
      if (match != null) {
        return htmlContent.replaceFirst(pattern, '');
      }
    }

    return htmlContent;
  }

  /// Restore image placeholders to actual img tags. One without an address,
  /// for a picture the book doesn't have, is left out.
  static String restoreImages(String htmlContent, List<String?> imageRefs) {
    // Repair garbled placeholders that AI may produce.
    String result = htmlContent.replaceAllMapped(
      RegExp(r'\{\{:(\d+)\}\}'),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    result = result.replaceAllMapped(
      RegExp(r'\{\{IMG\s*(\d+)\}\}', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    result = result.replaceAllMapped(
      RegExp(r'\{\{\s*IMG\s*:\s*(\d+)\s*\}\}', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    result = result.replaceAllMapped(
      RegExp(r'\{\{\s*IMG\s*:\s*(\d+)\s*n(?=\s|$)', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    result = result.replaceAllMapped(
      RegExp(r'\{\{\s*IMG\s*:\s*(\d+)(?=\s|$)', caseSensitive: false),
      (m) => '{{IMG:${m.group(1)}}}',
    );
    for (var i = 0; i < imageRefs.length; i++) {
      final placeholder = '{{IMG:$i}}';
      final src = imageRefs[i];
      final imgTag = src == null ? '' : '<img src="$src" alt="image-$i" />';
      result = result.replaceAll(placeholder, imgTag);
    }
    return result;
  }
}
