import 'package:html/parser.dart' as html_parser;
import 'package:html/dom.dart' as dom;

import '../../../../core/text/furigana.dart';
import 'cut_tags.dart';

/// Bidirectional converter between HTML (XHTML EPUB content) and Markdown
/// (for LLM translation input/output).
///
/// ## HTML → Markdown conventions
///  • `<ruby>BASE<rt>reading</rt></ruby>` → `{BASE|reading}` (see [Furigana]);
///    emphasis dots written as a reading → `*BASE*`
///  • `<span class="em-sesame">text</span>` → `==text==`
///  • `<em>`, `<i>`  → `*text*`
///  • `<strong>`, `<b>` → `**text**`
///  • `<sup>`  → `^text^`
///  • `<p>`  → paragraph (blank-line separated)
///  • `<h1>`–`<h6>` → `# text` … `###### text`
///  • `<br/>` → lone newline inside the paragraph block
///  • Blank `<p><br/></p>` paragraphs → skipped (visual spacing, not semantic),
///    except two or more in a row: a break between scenes, kept as two
///    empty lines (see [sceneGap])
///  • `<a href="...">text</a>` → `[text](...)`
///  • `{{IMG:N}}` image placeholders → passed through verbatim
///  • All other spans / divs / unknown elements → children only (class dropped)
///
/// ## Markdown → XHTML conventions (inverse of the above)
///  • `==text==` → `<span class="em-sesame">text</span>`
///  • `**text**` → `<strong>text</strong>`
///  • `*text*`   → `<em>text</em>`
///  • `^text^`   → `<sup>text</sup>`
///  • `# text`   → `<h1>text</h1>`, etc.
///  • Single newline between text lines → separate `<p>` paragraphs
///  • Double newline between text lines → `<br/><br/>` between paragraphs
///  • `[text](href)` → `<a href="href">text</a>`
///  • `{{IMG:N}}` → passed through for later restoration by EpubParser
class MarkdownConverter {
  /// What a break between scenes (two or more blank paragraphs in a row in
  /// the HTML) becomes: two empty lines between lines of text. One empty
  /// line is ordinary spacing.
  static const sceneGap = '\n\n\n';

  /// Written for each blank paragraph while walking; runs of two or more
  /// become [sceneGap], a lone one is dropped.
  static const _blankMark = '\x03';
  static const _gapMark = '\x02';

  /// Around a word and its reading while walking, so that readings given
  /// one character at a time can be put together afterwards.
  static const _rubyStart = '\x04';
  static const _rubyMiddle = '\x05';
  static const _rubyEnd = '\x06';
  static final _rubyRun = RegExp('(?:$_rubyStart[^$_rubyEnd]*$_rubyEnd)+');
  static final _rubyOne = RegExp(
    '$_rubyStart([^$_rubyMiddle]*)$_rubyMiddle([^$_rubyEnd]*)$_rubyEnd',
  );
  static final _blankRun = RegExp('$_blankMark(?:\\s*$_blankMark)+');

  /// Whether Markdown [lines] have a scene break right before line
  /// [index]: two or more empty lines after an earlier line with text.
  static bool gapBefore(List<String> lines, int index) {
    var empty = 0;
    for (var i = index - 1; i >= 0; i--) {
      if (lines[i].trim().isNotEmpty) return empty >= 2;
      empty++;
    }
    return false;
  }

  // Matches {{IMG:N}} image placeholder tokens.
  static final _imgRegex = RegExp(r'\{\{IMG:(\d+)\}\}');

  // ─────────────────────────────────────────────────────────────────────────
  // HTML → Markdown
  // ─────────────────────────────────────────────────────────────────────────

  /// Convert an HTML body fragment to Markdown suitable for LLM translation.
  static String htmlToMarkdown(String html) {
    // Protect {{IMG:N}} placeholders from the HTML parser by replacing them
    // with harmless sentinel tokens (control-char wrapped to avoid collisions).
    int phIdx = 0;
    final phMap = <String, String>{};
    final protectedHtml = CutTags.mend(html).replaceAllMapped(_imgRegex, (m) {
      final marker = '\x01PH${phIdx++}\x01';
      phMap[marker] = m.group(0)!;
      return marker;
    });

    final fragment = html_parser.parseFragment(protectedHtml);
    final buf = StringBuffer();
    for (final node in fragment.nodes) {
      _walkNode(node, buf);
    }

    var result = _writeRuby(
      buf.toString(),
    ).replaceAll(_blankRun, _gapMark).replaceAll(_blankMark, '');

    // Collapse 3+ consecutive newlines to a single blank line.
    result = result.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    result = result
        .replaceAll(RegExp('\\s*$_gapMark[\\s$_gapMark]*'), sceneGap)
        .trim();

    // Restore image placeholders.
    for (final entry in phMap.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }

    return result;
  }

  static void _walkNode(dom.Node node, StringBuffer buf) {
    if (node is dom.Text) {
      // Ignore formatting-only whitespace between block tags (common in
      // pretty-printed EPUB XHTML), otherwise paragraph separators become
      // unintended double newlines in Markdown.
      if (RegExp(r'^[\t\r\n ]+$').hasMatch(node.text)) {
        return;
      }
      buf.write(node.text);
      return;
    }

    if (node is! dom.Element) {
      // DocumentFragment, Comment, ProcessingInstruction, etc.
      for (final child in node.nodes) {
        _walkNode(child, buf);
      }
      return;
    }

    final tag = (node.localName ?? '').toLowerCase();

    switch (tag) {
      // ── Transparent block containers ───────────────────────────────────
      case 'html':
      case 'body':
      case 'div':
      case 'section':
      case 'article':
      case 'main':
      case 'aside':
      case 'header':
      case 'footer':
        _ensureBlankLine(buf);
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        _ensureBlankLine(buf);
        break;

      // ── Paragraph ──────────────────────────────────────────────────────
      case 'p':
        // Blank spacer paragraph (<p><br/></p>) represents an extra visual
        // gap; keep one extra newline so round-trip can emit <br/><br/>.
        if (_extractText(node).trim().isEmpty) {
          if (buf.isNotEmpty && !buf.toString().endsWith('\n\n')) {
            buf.write('\n');
          }
          buf.write(_blankMark);
          break;
        }

        _ensureParagraphBoundary(buf);
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        _ensureParagraphBoundary(buf);
        break;

      // ── Headings ───────────────────────────────────────────────────────
      case 'h1':
      case 'h2':
      case 'h3':
      case 'h4':
      case 'h5':
      case 'h6':
        final level = int.parse(tag.substring(1));
        _ensureBlankLine(buf);
        buf.write('#' * level);
        buf.write(' ');
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        _ensureBlankLine(buf);
        break;

      // ── Line break ─────────────────────────────────────────────────────
      case 'br':
        buf.write('\n');
        break;

      // ── Emphasis / italic ──────────────────────────────────────────────
      case 'em':
      case 'i':
        buf.write('*');
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        buf.write('*');
        break;

      // ── Bold ───────────────────────────────────────────────────────────
      case 'strong':
      case 'b':
        buf.write('**');
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        buf.write('**');
        break;

      // ── Superscript ────────────────────────────────────────────────────
      case 'sup':
        buf.write('^');
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        buf.write('^');
        break;

      // ── Subscript ──────────────────────────────────────────────────────
      case 'sub':
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        break;

      // ── Links ──────────────────────────────────────────────────────────
      case 'a':
        final href = node.attributes['href'] ?? '';
        if (href.isEmpty) {
          for (final child in node.nodes) {
            _walkNode(child, buf);
          }
          break;
        }
        final textBuf = StringBuffer();
        for (final child in node.nodes) {
          _walkNode(child, textBuf);
        }
        final linkText = textBuf.toString().trim();
        if (linkText.isEmpty) {
          buf.write(href);
        } else {
          buf.write('[$linkText]($href)');
        }
        break;

      // ── Span ───────────────────────────────────────────────────────────
      case 'span':
        final cls = node.attributes['class'] ?? '';
        if (cls.contains('em-sesame')) {
          // Sesame-dot emphasis (傍点) → *italic* in the translation output.
          buf.write('*');
          for (final child in node.nodes) {
            _walkNode(child, buf);
          }
          buf.write('*');
        } else {
          // All other spans: render children only (drop class).
          for (final child in node.nodes) {
            _walkNode(child, buf);
          }
        }
        break;

      // ── Ruby (furigana) ────────────────────────────────────────────────
      case 'ruby':
        _walkRuby(node, buf);
        break;

      case 'rt':
      case 'rp':
        // Outside a ruby element there is no word to put it over.
        break;

      // ── Image (already replaced by {{IMG:N}} at an earlier stage) ──────
      case 'img':
        break;

      // ── Skip metadata / scripting ──────────────────────────────────────
      case 'script':
      case 'style':
      case 'head':
        break;

      // ── Simple list support ────────────────────────────────────────────
      case 'ul':
      case 'ol':
        _ensureBlankLine(buf);
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        _ensureBlankLine(buf);
        break;

      case 'li':
        _ensureBlankLine(buf);
        buf.write('- ');
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        _ensureBlankLine(buf);
        break;

      // ── Unknown / unrecognised tags: keep text content, drop tag ───────
      default:
        for (final child in node.nodes) {
          _walkNode(child, buf);
        }
        break;
    }
  }

  /// Writes each word of a ruby element with the reading after it. One
  /// element may hold several (`<ruby>野<rt>の</rt>中<rt>なか</rt></ruby>`),
  /// or all the words first and then their readings (`<rb>`, `<rtc>`).
  static void _walkRuby(dom.Element ruby, StringBuffer buf) {
    final bases = <String>[];
    final readings = <String>[];
    final base = StringBuffer();

    void flush() {
      if (bases.isEmpty) return;
      if (bases.length == readings.length) {
        for (var i = 0; i < bases.length; i++) {
          buf.write(
            '$_rubyStart${bases[i]}$_rubyMiddle${readings[i]}$_rubyEnd',
          );
        }
      } else {
        buf.write(
          '$_rubyStart${bases.join()}$_rubyMiddle${readings.join()}$_rubyEnd',
        );
      }
      bases.clear();
      readings.clear();
    }

    void closeBase() {
      if (base.isEmpty) return;
      // A new word after readings: the one before is complete.
      if (readings.isNotEmpty) flush();
      bases.add(base.toString());
      base.clear();
    }

    void visit(dom.Element element) {
      for (final child in element.nodes) {
        final tag = child is dom.Element
            ? (child.localName ?? '').toLowerCase()
            : '';
        switch (tag) {
          case 'rt':
            closeBase();
            readings.add(_extractText(child).trim());
          case 'rp':
            break;
          case 'rb':
            closeBase();
            _walkNode(child, base);
            closeBase();
          case 'rbc':
          case 'rtc':
            visit(child as dom.Element);
          default:
            _walkNode(child, base);
        }
      }
    }

    visit(ruby);
    closeBase();
    flush();
  }

  /// Turns the marked words of [_walkRuby] into `{word|reading}`: the
  /// characters of one word that each had a reading become one word, and
  /// emphasis dots become italics.
  static String _writeRuby(String text) => text.contains(_rubyStart)
      ? text.replaceAllMapped(_rubyRun, (run) {
          final out = StringBuffer();
          final base = StringBuffer();
          final reading = StringBuffer();
          String? kind;
          void flush() {
            if (base.isEmpty) return;
            out.write(switch (kind) {
              'dots' => '*$base*',
              'none' => '$base',
              _ => Furigana.write('$base', '$reading'),
            });
            base.clear();
            reading.clear();
          }

          for (final m in _rubyOne.allMatches(run.group(0)!)) {
            final word = m.group(1)!;
            final over = m.group(2)!.replaceAll(RegExp(r'[{}|\n]'), '');
            final next = word.isEmpty || word.contains(RegExp(r'[{}|\n]'))
                ? 'none'
                : over.isEmpty
                ? 'none'
                : Furigana.isEmphasis(over)
                ? 'dots'
                : Furigana.isPronunciation(word, over)
                ? 'sound'
                : 'word';
            // Two words the author gave other words are two, not one.
            if (next != kind || next == 'word') flush();
            kind = next;
            base.write(word);
            reading.write(over);
          }
          flush();
          return out.toString();
        })
      : text;

  /// Recursively extract plain text from [node].
  static String _extractText(dom.Node node) {
    final sb = StringBuffer();
    if (node is dom.Text) {
      sb.write(node.text);
    } else if (node is dom.Element) {
      for (final child in node.nodes) {
        sb.write(_extractText(child));
      }
    }
    return sb.toString();
  }

  /// Ensure [buf] ends with at least one newline (paragraph separator).
  static void _ensureParagraphBoundary(StringBuffer buf) {
    final s = buf.toString();
    if (s.isEmpty || s.endsWith('\n')) return;
    buf.write('\n');
  }

  // Compatibility wrapper for existing call sites in non-paragraph tags.
  static void _ensureBlankLine(StringBuffer buf) {
    _ensureParagraphBoundary(buf);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Markdown → XHTML
  // ─────────────────────────────────────────────────────────────────────────

  /// Convert AI-translated Markdown back to valid XHTML body content.
  ///
  /// Newline semantics:
  /// - Single newline between non-empty lines => separate paragraphs.
  /// - Double newline between non-empty lines => `<br/>` between paragraphs.
  /// - Triple newline (a scene break) => two `<br/>`.
  /// `{{IMG:N}}` placeholders pass through unchanged for later restoration.
  static String markdownToXhtml(String markdown) {
    // Protect {{IMG:N}} tokens so inline-conversion regexes don't mangle them.
    int phIdx = 0;
    final phMap = <String, String>{};
    final protected = markdown.replaceAllMapped(_imgRegex, (m) {
      final marker = '\x01PH${phIdx++}\x01';
      phMap[marker] = m.group(0)!;
      return marker;
    });

    final normalized = protected
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final output = <String>[];
    int pendingBlankLines = 0;

    for (var line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        pendingBlankLines++;
        continue;
      }

      if (output.isNotEmpty && pendingBlankLines >= 1) {
        output.add('<br/>');
        // Two empty lines: a break between scenes, shown as a wider gap.
        if (pendingBlankLines >= 2) output.add('<br/>');
      }
      pendingBlankLines = 0;

      // Heading? (must be a single line starting with #+ followed by space)
      final headingMatch = RegExp(r'^(#{1,6}) +(.+)$').firstMatch(trimmed);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final content = _convertInline(headingMatch.group(2)!.trim());
        output.add('<h$level>$content</h$level>');
        continue;
      }

      final content = _convertInline(trimmed);
      if (content.isNotEmpty) {
        output.add('<p>$content</p>');
      }
    }

    var result = output.join('\n');

    // Restore image placeholders.
    for (final entry in phMap.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }

    return result;
  }

  /// Convert inline Markdown markers within [text] to XHTML inline elements.
  ///
  /// Order: bold (`**`) → italic (`*`) → dots (`==`) → sup.
  /// Bold must be processed before italic to avoid partial `**` matches.
  static String _convertInline(String text) {
    var s = text;

    // [text](href) -> <a href="href">text</a>
    s = s.replaceAllMapped(
      RegExp(r'\[([^\]]+?)\]\(([^\)\s]+(?:\s+"[^"]*")?)\)'),
      (m) {
        final label = m.group(1)!;
        final hrefWithOptionalTitle = m.group(2)!;
        final href = hrefWithOptionalTitle.split(' "').first.trim();
        return '<a href="$href">$label</a>';
      },
    );

    // **text** → <strong>text</strong>  (before * to avoid partial match)
    s = s.replaceAllMapped(
      RegExp(r'\*\*(.+?)\*\*'),
      (m) => '<strong>${m.group(1)}</strong>',
    );

    // *text* → <em>text</em>
    s = s.replaceAllMapped(
      RegExp(r'(?<!\*)\*(?!\*)(.+?)(?<!\*)\*(?!\*)'),
      (m) => '<em>${m.group(1)}</em>',
    );

    // ==text== → <span class="em-sesame">text</span>
    s = s.replaceAllMapped(
      RegExp('==(?=[^=])(.+?)=='),
      (m) => '<span class="em-sesame">${m.group(1)}</span>',
    );

    // ^text^ → <sup>text</sup>
    s = s.replaceAllMapped(
      RegExp(r'\^(.+?)\^'),
      (m) => '<sup>${m.group(1)}</sup>',
    );

    return s;
  }
}
