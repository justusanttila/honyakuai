import 'paragraph_item.dart';

/// Extracts [ParagraphItem]s from chapter body HTML for structured translation.
///
/// Only `<p>` elements are extracted, since those are the units of prose.
/// Inline HTML tags are stripped, leaving plain text — except `<a href="…">`
/// link elements, which are preserved so the AI can translate the link text
/// while keeping the href intact in the final EPUB.
/// Paragraphs that contain only image placeholders ({{IMG:N}}) are skipped —
/// the app handles those internally.
class ParagraphExtractor {
  /// Extract paragraphs from HTML body content.
  ///
  /// Returns a list of [ParagraphItem]s, each with a stable `id` matching
  /// the paragraph's position (`p0`, `p1`, …).
  static List<ParagraphItem> extract(String html) {
    final items = <ParagraphItem>[];
    final pTag = RegExp(
      r'<p(?:\s[^>]*)?>[\s\S]*?</p>',
      caseSensitive: false,
    );

    int idCounter = 0;
    for (final match in pTag.allMatches(html)) {
      final inner = _innerHtml(match.group(0)!);
      if (_isImageOnly(inner)) continue;
      final text = _stripTagsPreserveLinks(inner).trim();
      if (text.isEmpty) continue;
      items.add(ParagraphItem(id: 'p$idCounter', text: text));
      idCounter++;
    }
    return items;
  }

  /// Inject translated paragraphs back into [html].
  ///
  /// For each `<p>` in the original HTML (non-image `<p>`s in order):
  ///   - Replaces its inner text-bearing content with the corresponding
  ///     translation from [translations] (keyed by `id` like "p0").
  ///   - Preserves the `<p>` tag itself (with any attributes).
  ///   - Preserves `<em>`, `<strong>`, `<sup>`, `<br/>` tags that the
  ///     AI may emit inside the translated text.
  ///   - Drops `<span>` wrappers.
  ///   - Image-only `<p>`s are left completely unchanged.
  static String inject(String html, Map<String, String> translations) {
    if (translations.isEmpty) return html;

    final pTag = RegExp(
      r'<p(\s[^>]*)?>[\s\S]*?</p>',
      caseSensitive: false,
    );

    int idCounter = 0;
    return html.replaceAllMapped(pTag, (match) {
      final full = match.group(0)!;
      final attrs = match.group(1) ?? '';
      final inner = _innerHtml(full);

      // Mirror the EXACT same skip conditions as extract() so the counters
      // stay in sync.  Any paragraph skipped here must also be skipped there.
      if (_isImageOnly(inner)) return full; // image-only: not translated, not counted
      if (_stripTags(inner).trim().isEmpty) return full; // spacer/empty: not translated, not counted

      final id = 'p$idCounter';
      idCounter++;

      final translated = translations[id];
      if (translated == null || translated.isEmpty) return ''; // Skip missing translations

      // Keep allowed inline formatting; drop <span> wrappers.
      final safe = _sanitizeTranslation(translated);
      return '<p$attrs>$safe</p>';
    });
  }

  // ---------------------------------------------------------------------------

  static String _innerHtml(String pElement) {
    // Extract everything between first > and last <
    final start = pElement.indexOf('>');
    if (start < 0) return '';
    final end = pElement.lastIndexOf('<');
    if (end <= start) return '';
    return pElement.substring(start + 1, end);
  }

  static bool _isImageOnly(String inner) {
    // Strip image placeholders and whitespace; if nothing remains → image-only
    final stripped =
        inner.replaceAll(RegExp(r'\{\{IMG:\d+\}\}'), '').trim();
    return stripped.isEmpty;
  }

  static String _stripTags(String html) => html
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Like [_stripTags] but preserves `<a href="…">…</a>` link elements intact
  /// so that the AI can translate the link text and we can pass it through to
  /// the final EPUB with the href unchanged.
  static String _stripTagsPreserveLinks(String html) {
    // Remove every tag except <a ...> and </a>.
    var result = html.replaceAll(
      RegExp(r'<(?!/?a\b)[^>]+>', caseSensitive: false),
      '',
    );
    result = result.replaceAll(RegExp(r'\s+'), ' ').trim();
    return result;
  }

  /// Remove tags not in the safe-list from translated text.
  /// Allowed: a (href links), em, strong, sup, br, i, b.
  /// Span tags are unwrapped (keep inner content).
  static String _sanitizeTranslation(String text) {
    // Unwrap <span> — keep inner content
    var result = text.replaceAllMapped(
      RegExp(r'<span[^>]*>([\s\S]*?)</span>', caseSensitive: false),
      (m) => m.group(1)!,
    );
    // Strip any remaining disallowed tags
    result = result.replaceAll(
      RegExp(
        r'<(?!/?(?:a|em|strong|sup|br|i|b)(?:\s[^>]*)?)(?:[^>]*)>',
        caseSensitive: false,
      ),
      '',
    );
    return result;
  }
}
