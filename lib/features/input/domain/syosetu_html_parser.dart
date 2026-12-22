import 'dart:io';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import '../../translation/data/models/translatable_chapter.dart';
import 'book_input_parser.dart';

/// [BookInputParser] for the Syosetu / なろう series HTML export format.
///
/// The expected structure is a single HTML file produced by copy-pasting or
/// scraping Syosetu novel pages.  The document looks like:
///
/// ```html
/// <title>Novel Title</title>
/// …
/// <h1 class="p-novel__title p-novel__title--rensai">001　Chapter Title</h1>
/// <div class="p-novel__body">
///   <div class="js-novel-text p-novel__text p-novel__text--preface">…</div>
///   <div class="js-novel-text p-novel__text">…main body…</div>
///   <div class="js-novel-text p-novel__text p-novel__text--afterword">…</div>
/// </div>
/// ```
///
/// * The `<title>` element supplies the book title.
/// * Every `<h1 class="p-novel__title…">` element marks a new chapter.
/// * The following `<div class="p-novel__body">` contains the chapter content.
/// * The main translatable text lives inside the sibling div that has the
///   `p-novel__text` class but **not** the `--preface` or `--afterword`
///   modifier.  The preface and afterword sections are included in the
///   exported HTML so they can optionally be translated, but they are
///   appended after the main body.
class SyosetuHtmlParser extends BookInputParser {
  @override
  String get id => 'syosetu_html';

  @override
  String get displayName => 'Syosetu HTML';

  @override
  List<String> get supportedExtensions => const ['.html', '.txt'];

  @override
  Future<BookParseResult> parse(String filePath) async {
    final raw = await File(filePath).readAsString();
    return parseContent(raw);
  }

  /// Web novels put one blank line between groups of paragraphs as plain
  /// spacing; a run of this many or more marks a break between scenes
  /// ("pressing enter three times").
  static const sceneGapBlankLines = 2;

  /// How a scene break is kept in a chapter's HTML: two blank paragraphs,
  /// which `MarkdownConverter` turns into a gap.
  static const sceneGapHtml = '<p><br></p><p><br></p>';

  /// Whether [p] holds no text and no picture.
  static bool isBlankLine(dom.Element p) =>
      p.text.trim().isEmpty && p.querySelector('img') == null;

  static final RegExp _tagPrefixRegExp = RegExp(r'^(<[^>]+>\s*)+');

  bool _isDialogueLine(String htmlLine) {
    final withoutLeadingTags = htmlLine
        .replaceFirst(_tagPrefixRegExp, '')
        .trim();
    if (withoutLeadingTags.isEmpty) return false;

    // Common dialogue markers in JP/EN text exports.
    const dialogueStarts = ['「', '『', '“', '"', '（', '>', '＞', '&gt;'];
    return dialogueStarts.any(withoutLeadingTags.startsWith);
  }

  String _normalizeDivToParagraph(dom.Element div) {
    final paragraphNodes = div.querySelectorAll('p');

    if (paragraphNodes.isEmpty) {
      final fallback = div.innerHtml.trim();
      if (fallback.isEmpty) return '';
      return '<p>$fallback</p>';
    }

    final nonDialogueLines = <String>[];
    final paragraphs = <String>[];
    // Blank lines seen since the last line with text.
    var blankRun = 0;

    void flushNonDialogueParagraph() {
      if (nonDialogueLines.isEmpty) return;
      paragraphs.add('<p>${nonDialogueLines.join('<br>')}</p>');
      nonDialogueLines.clear();
    }

    for (final p in paragraphNodes) {
      final inner = p.innerHtml.trim();

      // A line with nothing on it (`<p><br></p>`, or only spaces).
      if (isBlankLine(p)) {
        // In Syosetu exports, a standalone <br> line is a paragraph boundary.
        flushNonDialogueParagraph();
        blankRun++;
        continue;
      }
      if (blankRun >= sceneGapBlankLines && paragraphs.isNotEmpty) {
        // Two or more blank lines in a row: the author's break between
        // scenes, kept as two blank paragraphs (see [sceneGapHtml]).
        paragraphs.add(sceneGapHtml);
      }
      blankRun = 0;

      final id = p.attributes['id'];
      final lineHtml = (id != null && id.isNotEmpty)
          ? '<span id="$id">$inner</span>'
          : inner;

      if (_isDialogueLine(inner)) {
        // Dialogue must always be isolated in its own paragraph.
        flushNonDialogueParagraph();
        paragraphs.add('<p>$lineHtml</p>');
        continue;
      }

      if (id != null && id.isNotEmpty) {
        nonDialogueLines.add('<span id="$id">$inner</span>');
      } else {
        nonDialogueLines.add(inner);
      }
    }

    flushNonDialogueParagraph();
    if (paragraphs.isEmpty) return '';
    return paragraphs.join();
  }

  /// Replaces each illustration with an `{{IMG:N}}` placeholder (the way
  /// EPUB pictures are kept) and adds its address to [refs]. Narou wraps
  /// an illustration in a link to its page on the picture host; only the
  /// picture is kept.
  static String extractImages(String html, List<String> refs) {
    final unlinked = html.replaceAllMapped(
      RegExp(r'<a\b[^>]*>\s*(<img\b[^>]*>)\s*</a>', caseSensitive: false),
      (m) => m.group(1)!,
    );
    return unlinked.replaceAllMapped(
      RegExp(
        r'''<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["'][^>]*>''',
        caseSensitive: false,
      ),
      (m) {
        var src = m.group(1)!.replaceAll('&amp;', '&').trim();
        if (src.startsWith('//')) src = 'https:$src';
        refs.add(src);
        return '{{IMG:${refs.length - 1}}}';
      },
    );
  }

  /// Parses raw HTML [content]. Its chapters are numbered from [from], for
  /// ones that come after those a book has.
  BookParseResult parseContent(String content, {int from = 0}) {
    final doc = html_parser.parse(content);

    // ── Book title ────────────────────────────────────────────────────────────
    final titleEl = doc.querySelector('title');
    final bookTitle = titleEl?.text.trim() ?? 'Unknown Title';
    final authorMeta = doc
        .querySelector('meta[name="author"]')
        ?.attributes['content']
        ?.trim();
    final bookAuthor = (authorMeta == null || authorMeta.isEmpty)
        ? 'Unknown Author'
        : authorMeta;

    // ── Chapters ──────────────────────────────────────────────────────────────
    final chapters = <TranslatableChapter>[];
    var chapterIndex = from;

    void tryAppendChapter(
      String chapterTitle,
      dom.Element bodyDiv, {
      String? sourceUrl,
      int? siteNumber,
    }) {
      // Only parse the plain main-body class form requested by user:
      // div class="js-novel-text p-novel__text"
      final mainDivs = bodyDiv
          .querySelectorAll('div.js-novel-text.p-novel__text')
          .where((el) => el.classes.length == 2)
          .toList();

      // Build combined inner HTML preserving paragraph IDs.
      final htmlParts = <String>[];
      for (final div in mainDivs) {
        final normalized = _normalizeDivToParagraph(div);
        if (normalized.isNotEmpty) {
          htmlParts.add(normalized);
        }
      }
      final imageRefs = <String>[];
      final htmlContent = extractImages(htmlParts.join('<br>'), imageRefs);

      if (htmlContent.isEmpty) return;

      chapters.add(
        TranslatableChapter(
          id: 'chapter_$chapterIndex',
          title: chapterTitle,
          htmlContent: htmlContent,
          htmlPrefix: '',
          htmlSuffix: '',
          imageRefs: imageRefs,
          originalFilename: 'chapter_$chapterIndex.xhtml',
          pageType: 'chapter',
          sourceHref: 'chapter_$chapterIndex.xhtml',
          sourceUrl: sourceUrl,
          siteNumber: siteNumber,
        ),
      );

      chapterIndex++;
    }

    final articleNodes = doc.querySelectorAll('article.p-novel');
    if (articleNodes.isNotEmpty) {
      for (final container in articleNodes) {
        final h1 = container.querySelector('h1.p-novel__title--rensai');
        if (h1 == null) continue;

        final bodyDiv = container.querySelector('div.p-novel__body');
        if (bodyDiv == null) continue;

        tryAppendChapter(
          h1.text.trim(),
          bodyDiv,
          sourceUrl: _webAddress(container.attributes['data-source']),
          siteNumber: int.tryParse(container.attributes['data-episode'] ?? ''),
        );
      }
    } else {
      // Fallback for older tests/inputs that are not wrapped in <article>.
      final chapterHeadings = doc.querySelectorAll('h1.p-novel__title--rensai');
      for (final h1 in chapterHeadings) {
        var sibling = h1.nextElementSibling;
        while (sibling != null &&
            !(sibling.localName == 'div' &&
                sibling.classes.contains('p-novel__body'))) {
          if (sibling.localName == 'h1' &&
              sibling.classes.contains('p-novel__title--rensai')) {
            sibling = null;
            break;
          }
          sibling = sibling.nextElementSibling;
        }

        if (sibling == null) continue;
        tryAppendChapter(h1.text.trim(), sibling);
      }
    }

    return BookParseResult(
      title: bookTitle,
      author: bookAuthor,
      chapters: chapters,
      sourceUrl: _webAddress(
        doc.querySelector('link[rel="canonical"]')?.attributes['href'],
      ),
    );
  }

  /// [value] when it is a web page's address.
  static String? _webAddress(String? value) {
    final v = value?.trim();
    if (v == null) return null;
    final uri = Uri.tryParse(v);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    return v;
  }
}
