import 'package:epubx/epubx.dart';
import 'package:path/path.dart' as p;

import '../models/translation_batch.dart';

class TranslatableChapter {
  final String id;
  final String title;
  final String htmlContent; // Body-only content sent to the translator
  final String htmlPrefix; // Original document up to <body>
  final String
      htmlSuffix; // Original closing </body></html> (or trailing markup)
  final List<String> imageRefs;
  final String pageType;
  final String? sourceHref;
  final String? originalFilename; // Preserve original XHTML filename

  const TranslatableChapter({
    required this.id,
    required this.title,
    required this.htmlContent,
    required this.htmlPrefix,
    required this.htmlSuffix,
    required this.imageRefs,
    this.pageType = 'chapter',
    this.sourceHref,
    this.originalFilename,
  });
}

class EpubPipeline {
  final EpubBook book;

  EpubPipeline({required this.book});

  /// Extract chapter titles from the EPUB's table of contents (nav document)
  Map<String, String> _extractTocTitles() {
    final tocTitles = <String, String>{};
    try {
      final pkg = book.Schema?.Package;
      final manifestItems = pkg?.Manifest?.Items ?? [];
      // Find the nav item
      final navItems = manifestItems.where(
        (item) => item.MediaType == 'application/xhtml+xml' && item.Properties == 'nav',
      );
      if (navItems.isEmpty) return tocTitles;
      final navItem = navItems.first;

      final navFile = book.Content?.Html?[navItem.Href];
      if (navFile == null) return tocTitles;

      final navContent = navFile.Content ?? '';
      final navDir = p.dirname(navItem.Href!);
      // Parse <a> tags in nav
      final aRegex = RegExp(r'<a[^>]+href="([^"]+)"[^>]*>([^<]+)</a>', caseSensitive: false);
      for (final match in aRegex.allMatches(navContent)) {
        final href = match.group(1)?.split('#').first; // Remove fragment
        final title = _stripHtmlTags(match.group(2) ?? '').trim();
        if (href != null && title.isNotEmpty) {
          // Store with multiple keys for better matching
          final resolvedHref = p.normalize(p.join(navDir, href));
          tocTitles[href] = title; // Original href
          tocTitles[resolvedHref] = title; // Resolved href
          tocTitles[p.normalize(href)] = title; // Normalized original
        }
      }
    } catch (e) {
      // Ignore errors
    }
    return tocTitles;
  }

  /// Parse EPUB structure and extract chapters from content documents
  /// Extracts all XHTML files in spine order and preserves original filenames
  Future<List<TranslatableChapter>> extractChapters() async {
    final chapters = <TranslatableChapter>[];

    // Extract titles from TOC
    final tocTitles = _extractTocTitles();

    // Get all HTML files in spine order for completeness
    final htmlFiles = book.Content?.Html ?? {};
    final pkg = book.Schema?.Package;
    final manifestItems = pkg?.Manifest?.Items ?? [];
    final spineItems = pkg?.Spine?.Items ?? [];

    // Build ID-to-Href map
    final idToHref = <String, String>{
      for (final item in manifestItems)
        if (item.Id != null && item.Href != null) item.Id!: item.Href!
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

    // Get front matter hrefs to exclude from chapters
    final frontMatterHrefs = <String>{};
    final coverHref = _findSourceCoverHref();
    if (coverHref != null) {
      frontMatterHrefs.add(coverHref);
    }
    frontMatterHrefs.addAll(_collectFrontMatterHrefs());

    int chapterIndex = 0;

    for (final href in spineHrefs) {
      // Skip front matter pages
      if (frontMatterHrefs.contains(href)) {
        continue;
      }

      final file = htmlFiles[href];
      if (file == null) continue;

      final rawHtml = file.Content ?? '';
      final split = _splitHtml(rawHtml);
      String htmlContent = split['body'] ?? rawHtml;
      if (htmlContent.isEmpty) continue;

      final imageRefs = <String>[];
      final imagePattern = RegExp(r'<img[^>]+src="([^"]+)"[^>]*>');
      int imageIndex = 0;
      htmlContent = htmlContent.replaceAllMapped(imagePattern, (match) {
        final src = match.group(1) ?? '';
        imageRefs.add(src);
        return '{{IMG:${imageIndex++}}}';
      });

      // Extract chapter title from TOC with multiple lookup attempts
      String? title = tocTitles[href] ?? 
                     tocTitles[p.normalize(href)] ?? 
                     tocTitles[file.FileName];
      
      // Use empty string if no title found (don't generate Chapter X)
      if (title == null || title.isEmpty) {
        title = '';
      }

      // If we have a title, remove it from the content to avoid duplication
      if (title.isNotEmpty) {
        // Normalize title for matching (handle extra whitespace, line breaks, etc.)
        final titleWords = title.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(r'\s+');
        
        // Try to find and remove the title from various tag types
        // Look for the title anywhere in the first ~500 chars (not just at start)
        final patterns = [
          // Heading tags (h1-h6)
          RegExp(r'<h[1-6][^>]*>\s*' + titleWords + r'\s*</h[1-6]>', caseSensitive: false),
          // Paragraph tags
          RegExp(r'<p[^>]*>\s*' + titleWords + r'\s*</p>', caseSensitive: false),
          // Div tags
          RegExp(r'<div[^>]*>\s*' + titleWords + r'\s*</div>', caseSensitive: false),
          // Span tags
          RegExp(r'<span[^>]*>\s*' + titleWords + r'\s*</span>', caseSensitive: false),
          // Strong/bold tags
          RegExp(r'<strong[^>]*>\s*' + titleWords + r'\s*</strong>', caseSensitive: false),
          RegExp(r'<b[^>]*>\s*' + titleWords + r'\s*</b>', caseSensitive: false),
        ];
        
        // Try each pattern and remove first match found
        for (final pattern in patterns) {
          final match = pattern.firstMatch(htmlContent);
          if (match != null) {
            htmlContent = htmlContent.replaceFirst(pattern, '');
            break;
          }
        }
      }

      chapters.add(TranslatableChapter(
        id: 'ch_${chapterIndex.toString().padLeft(3, '0')}',
        title: title,
        htmlContent: htmlContent,
        htmlPrefix: split['prefix'] ?? '',
        htmlSuffix: split['suffix'] ?? '',
        imageRefs: imageRefs,
        originalFilename: file.FileName,
      ));

      chapterIndex++;
    }

    return chapters;
  }

  /// Build an end-notes XHTML page with accumulated footnotes
  static String buildFootnotesPage(Map<int, String> footnotes) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln(
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">');
    buffer.writeln('<head><title>Notes</title></head>');
    buffer.writeln('<body>');
    buffer.writeln('<h1>Notes</h1>');
    buffer.writeln('<ol>');

    for (final entry in footnotes.entries) {
      final id = entry.key;
      final text = entry.value;
      buffer.writeln('<li id="fn-$id">');
      buffer.writeln(text);
      buffer.writeln(' <a href="#fnref-$id">↩</a>');
      buffer.writeln('</li>');
    }

    buffer.writeln('</ol>');
    buffer.writeln('</body>');
    buffer.writeln('</html>');

    return buffer.toString();
  }

  /// Extract front matter (cover, illustrations, TOC) before chapters
  Future<List<TranslatableChapter>> extractFrontMatter() async {
    final frontPages = <TranslatableChapter>[];

    // Extract cover if exists
    final coverHref = _findSourceCoverHref();
    if (coverHref != null) {
      final file = book.Content?.Html?[coverHref];
      if (file != null) {
        final rawHtml = file.Content ?? '';
        final split = _splitHtml(rawHtml);
        String htmlContent = split['body'] ?? rawHtml;
        final imageRefs = <String>[];
        final imagePattern = RegExp(r'<img[^>]+src="([^"]+)"[^>]*>');
        int imageIndex = 0;
        htmlContent = htmlContent.replaceAllMapped(imagePattern, (match) {
          final src = match.group(1) ?? '';
          imageRefs.add(src);
          return '{{IMG:${imageIndex++}}}';
        });

        frontPages.add(TranslatableChapter(
          id: 'cover',
          title: 'Cover',
          htmlContent: htmlContent,
          htmlPrefix: split['prefix'] ?? '',
          htmlSuffix: split['suffix'] ?? '',
          imageRefs: imageRefs,
          pageType: 'cover',
          sourceHref: coverHref,
          originalFilename: file.FileName,
        ));
      }
    }

    // Extract front pages (before first chapter)
    final frontHrefs = _collectFrontMatterHrefs();
    for (var i = 0; i < frontHrefs.length; i++) {
      final href = frontHrefs[i];
      final file = book.Content?.Html?[href];
      if (file != null) {
        final rawHtml = file.Content ?? '';
        final split = _splitHtml(rawHtml);
        String htmlContent = split['body'] ?? rawHtml;
        final imageRefs = <String>[];
        final imagePattern = RegExp(r'<img[^>]+src="([^"]+)"[^>]*>');
        int imageIndex = 0;
        htmlContent = htmlContent.replaceAllMapped(imagePattern, (match) {
          final src = match.group(1) ?? '';
          imageRefs.add(src);
          return '{{IMG:${imageIndex++}}}';
        });

        frontPages.add(TranslatableChapter(
          id: 'front_$i',
          title: 'Front Matter ${i + 1}',
          htmlContent: htmlContent,
          htmlPrefix: split['prefix'] ?? '',
          htmlSuffix: split['suffix'] ?? '',
          imageRefs: imageRefs,
          pageType: 'front',
          sourceHref: href,
          originalFilename: file.FileName,
        ));
      }
    }

    return frontPages;
  }

  /// Split HTML into prefix (before <body>), body inner HTML, and suffix (after </body>)
  Map<String, String> _splitHtml(String html) {
    final bodyRegex =
        RegExp(r'(<body[^>]*>)([\s\S]*?)(</body>)', caseSensitive: false);
    final match = bodyRegex.firstMatch(html);
    if (match != null) {
      final start = match.start;
      final prefix = html.substring(0, match.start + match.group(1)!.length);
      final body = match.group(2) ?? '';
      final suffix =
          html.substring(start + match.group(1)!.length + body.length);
      return {
        'prefix': prefix,
        'body': body,
        'suffix': suffix,
      };
    }
    return {'body': html, 'prefix': '', 'suffix': ''};
  }

  String? _findSourceCoverHref() {
    try {
      final htmlFiles = book.Content?.Html ?? {};
      final pkg = book.Schema?.Package;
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

  List<String> _collectFrontMatterHrefs() {
    try {
      final htmlFiles = book.Content?.Html ?? {};
      if (htmlFiles.isEmpty) return [];

      final pkg = book.Schema?.Package;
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

      int firstChapterIndex = orderedHrefs.length;
      for (int i = 0; i < orderedHrefs.length; i++) {
        final lowerHref = orderedHrefs[i].toLowerCase();
        if (lowerHref.contains('toc') || lowerHref.contains('nav')) continue;

        final file = htmlFiles[orderedHrefs[i]];
        if (file == null) continue;

        final content = file.Content ?? '';
        final textLength = _visibleTextLength(content);

        if (textLength > 500 &&
            !lowerHref.contains('front') &&
            !lowerHref.contains('title') &&
            !lowerHref.contains('cover')) {
          firstChapterIndex = i;
          break;
        }
      }

      final frontHrefs = <String>[];
      for (int i = 0; i < firstChapterIndex; i++) {
        final href = orderedHrefs[i];
        final lowerHref = href.toLowerCase();
        final file = htmlFiles[href];
        if (file == null) continue;

        if (lowerHref.contains('toc') ||
            lowerHref.contains('nav') ||
            lowerHref.contains('cover') ||
            lowerHref.contains('title')) {
          continue;
        }

        final content = file.Content ?? '';
        final contentLower = content.toLowerCase();

        if (contentLower.contains('epub:type="cover"') ||
            contentLower.contains('epub:type="titlepage"')) {
          continue;
        }

        frontHrefs.add(href);
      }

      return frontHrefs;
    } catch (_) {
      return [];
    }
  }

  int _visibleTextLength(String html) {
    final stripped = html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return stripped.length;
  }

  /// Restore image placeholders to actual img tags in XHTML.
  /// If rebaseRelative is true, relative paths are prefixed with "../" to account
  /// for chapter files living in xhtml/ while images stay at root/Images.
  static String restoreImages(
    String htmlContent,
    List<String> imageRefs, {
    bool rebaseRelative = false,
  }) {
    String result = htmlContent;
    for (var i = 0; i < imageRefs.length; i++) {
      final placeholder = '{{IMG:$i}}';
      var src = imageRefs[i];

      if (rebaseRelative) {
        final lower = src.toLowerCase();
        final isAbsolute = lower.startsWith('http://') ||
            lower.startsWith('https://') ||
            lower.startsWith('data:') ||
            src.startsWith('/');
        if (!isAbsolute && !src.startsWith('../')) {
          src = '../$src';
        }
      }

      final imgTag = '<img src="$src" alt="image-$i" />';
      result = result.replaceAll(placeholder, imgTag);
    }
    return result;
  }

  /// Build translation batches based on token/character count
  /// Groups all pages (front matter + chapters) into batches for API calls
  /// Each batch stays under ~50KB to avoid excessive token usage
  Future<List<TranslationBatch>> buildTranslationBatches({
    int maxBatchSizeBytes = 15000, // Reduced to 15KB for smaller batches
  }) async {
    // Extract all pages: front matter + chapters
    final frontMatter = await extractFrontMatter();
    final chapters = await extractChapters();
    final allPages = [...frontMatter, ...chapters];

    if (allPages.isEmpty) {
      return [];
    }

    // Split long pages at <br/> tags to create smaller sub-pages
    final allSubPages = <TranslatableChapter>[];
    for (final page in allPages) {
      if (page.htmlContent.length <= maxBatchSizeBytes) {
        allSubPages.add(page);
      } else {
        // Split at <br/> tags
        final brRegex = RegExp(r'<br\s*/?>', caseSensitive: false);
        final parts = page.htmlContent.split(brRegex);
        if (parts.length <= 1) {
          // No <br/>, can't split, add as is
          allSubPages.add(page);
        } else {
          // Reconstruct sub-contents, each ending with <br/>
          final subContents = <String>[];
          var currentContent = '';
          for (int i = 0; i < parts.length; i++) {
            currentContent += parts[i];
            if (i < parts.length - 1) {
              currentContent += '<br/>'; // Reinsert <br/>
            }
            // If this sub-content exceeds threshold or is the last part, create sub-page
            if (currentContent.length >= maxBatchSizeBytes || i == parts.length - 1) {
              if (currentContent.isNotEmpty) {
                subContents.add(currentContent);
                currentContent = '';
              }
            }
          }
          // Create sub-pages
          for (int i = 0; i < subContents.length; i++) {
            final subId = subContents.length > 1 ? '${page.id}_part_${i + 1}' : page.id;
            final subTitle = subContents.length > 1 ? '${page.title} (Part ${i + 1})' : page.title;
            allSubPages.add(TranslatableChapter(
              id: subId,
              title: subTitle,
              htmlContent: subContents[i],
              htmlPrefix: page.htmlPrefix,
              htmlSuffix: page.htmlSuffix,
              imageRefs: page.imageRefs, // Shared image refs
              pageType: page.pageType,
              sourceHref: page.sourceHref,
              originalFilename: page.originalFilename,
            ));
          }
        }
      }
    }

    final batches = <TranslationBatch>[];
    var currentBatch = <TranslatableChapter>[];
    var currentSize = 0;
    int batchId = 0;

    for (final page in allSubPages) {
      final pageSize = page.htmlContent.length;

      // If single page exceeds limit, put it in its own batch
      if (pageSize > maxBatchSizeBytes) {
        if (currentBatch.isNotEmpty) {
          batches.add(_createBatch(batchId, currentBatch));
          batchId++;
          currentBatch = [];
          currentSize = 0;
        }
        batches.add(_createBatch(batchId, [page]));
        batchId++;
        continue;
      }

      // If adding this page would exceed limit, start new batch
      if (currentSize + pageSize > maxBatchSizeBytes && currentBatch.isNotEmpty) {
        batches.add(_createBatch(batchId, currentBatch));
        batchId++;
        currentBatch = [];
        currentSize = 0;
      }

      currentBatch.add(page);
      currentSize += pageSize;
    }

    // Add remaining pages
    if (currentBatch.isNotEmpty) {
      batches.add(_createBatch(batchId, currentBatch));
    }

    return batches;
  }

  /// Helper: create a batch from a list of pages
  TranslationBatch _createBatch(int id, List<TranslatableChapter> pages) {
    final contentLength =
        pages.fold<int>(0, (sum, p) => sum + p.htmlContent.length);
    final label = pages.length == 1
        ? pages.first.title
        : '${pages.first.title}...${pages.last.title}';

    return TranslationBatch(
      id: id,
      label: label,
      pageIds: pages.map((p) => p.id).toList(),
      pageCount: pages.length,
      approxContentLength: contentLength,
    );
  }

  /// Strip HTML tags from text, preserving the inner text
  static String _stripHtmlTags(String html) {
    return html.replaceAll(RegExp(r'<[^>]*>'), '').trim();
  }
}
