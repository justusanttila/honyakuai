import 'dart:convert';

import 'package:json_repair_flutter/json_repair_flutter.dart';

/// Stray JSON punctuation some models leave at the end of a page.
///
/// A translated page reaches the app as a string inside the model's tool
/// call (or inside JSON written as text). Some models, or the provider's
/// parser for their tool-call format, close the call badly and the closing
/// `}` (sometimes with `"`, `]` or `,`) ends up inside the last page's
/// string. The page then ends in "…he said.}" and the brace shows at the
/// end of the chapter. This is not tied to one model, so every answer goes
/// through [repairAnswer] and [strip].
abstract final class JsonDebris {
  /// A quote as models write it in tool arguments: plain, escaped, or
  /// Gemma's `<|"|>` string token.
  static const String _q = r'(?:\\?"|<\|"\|>)';

  /// Where the rest of the tool call starts inside a page string. The
  /// `glossary_entries` key is cut with any quotes, braces, commas and
  /// space before it, in any order. Page keys and `summaries` only count after a closing
  /// quote or brace and a comma, so prose like "p2: …" is left alone.
  static final RegExp _leak = RegExp(
    '(?:(?:$_q|[\\s},])*$_q?(glossary_entries)$_q?'
    '|(?:$_q\\s*\\}?|\\})\\s*,\\s*$_q(p\\d+|summaries)$_q)\\s*:',
  );

  /// Tokens that end or start a tool call in Gemma's format (and similar
  /// formats). Seen inside a page when the provider did not split two
  /// calls the model made in one turn.
  static final RegExp _callToken = RegExp(
    r'<\|?(?:tool_call|tool_response|end_of_turn|start_of_turn)\|?>',
  );

  /// [answer] with the rest of the tool call taken back out of its pages.
  ///
  /// When a model or provider loses the closing quote of a page, the JSON
  /// after it (`", "glossary_entries": []}` or the next page) is read as
  /// part of that page's text and shows at the end of the chapter. This
  /// cuts it off and reads the fields it held: a page or glossary the
  /// answer lacks is taken from it, so nothing the model wrote is lost.
  static Map<String, dynamic> repairAnswer(Map<String, dynamic> answer) {
    final pagesValue = answer['pages'];
    final content = answer['content'];
    if (pagesValue is! Map && content is! String) return answer;
    final out = Map<String, dynamic>.from(answer);
    final recovered = <String, dynamic>{};

    if (pagesValue is Map) {
      final pages = Map<String, dynamic>.from(pagesValue);
      // A recovered page can hold the next leak, so go until none is left.
      for (var round = 0; round < 64; round++) {
        var changed = false;
        for (final key in pages.keys.toList()) {
          final value = pages[key];
          if (value is! String) continue;
          final cut = _cut(value);
          if (cut == null) continue;
          pages[key] = cut.text;
          changed = true;
          cut.fields.forEach((k, v) {
            if (RegExp(r'^p\d+$').hasMatch(k)) {
              if (v is String && !_hasText(pages[k])) pages[k] = v;
            } else {
              recovered[k] = v;
            }
          });
        }
        if (!changed) break;
      }
      out['pages'] = pages;
    } else if (content is String) {
      final cut = _cut(content);
      if (cut != null) {
        out['content'] = cut.text;
        recovered.addAll(cut.fields);
      }
    }

    final glossary = recovered['glossary_entries'];
    final current = out['glossary_entries'];
    if (glossary is List && (current is! List || current.isEmpty)) {
      out['glossary_entries'] = glossary;
    }
    if (recovered['summaries'] case final Map summaries
        when out['summaries'] is! Map) {
      out['summaries'] = summaries;
    }
    return out;
  }

  static bool _hasText(Object? value) =>
      value is String && value.trim().isNotEmpty;

  /// [text] cut where a leaked tool call starts, with the fields that
  /// could be read from the leaked part. Null when nothing leaked.
  static ({String text, Map<String, dynamic> fields})? _cut(String text) {
    final match = _leak.firstMatch(text);
    final call = _callToken.firstMatch(text);
    if (call != null && (match == null || call.start < match.start)) {
      // The model's tool-call tokens: what follows is a second call (often
      // the same translation again), which would double every paragraph.
      return (text: text.substring(0, call.start), fields: const {});
    }
    if (match == null) return null;
    final key = match.group(1) ?? match.group(2)!;
    final keyStart = text.indexOf(key, match.start);
    // Start the object at the key's opening quote, if it had one.
    var from = keyStart;
    final before = text.substring(match.start, keyStart);
    if (before.endsWith('<|"|>')) {
      from -= 5;
    } else if (before.endsWith(r'\"')) {
      from -= 2;
    } else if (before.endsWith('"')) {
      from -= 1;
    }
    return (
      text: _keepClosers(
        text.substring(0, match.start),
        text.substring(match.start, from),
      ),
      fields: _readFields('{${text.substring(from)}'),
    );
  }

  /// The JSON fields in a leaked [tail], as well as they can be read.
  static Map<String, dynamic> _readFields(String tail) {
    final plain = tail
        .replaceAll('<|"|>', '"')
        .replaceAll(RegExp(r'<\|?[a-z_]+\|?>'), '')
        .trimRight();
    for (final candidate in [plain, plain.replaceAll(r'\"', '"')]) {
      var json = candidate;
      // The outer object's closing braces can follow.
      for (var i = 0; i < 4; i++) {
        try {
          final decoded = jsonDecode(json);
          if (decoded is Map) return Map<String, dynamic>.from(decoded);
        } on FormatException {
          // Try with one brace fewer.
        }
        if (!json.endsWith('}')) break;
        json = json.substring(0, json.length - 1).trimRight();
      }
    }
    try {
      final repaired = repairJson(plain);
      if (repaired is Map) return Map<String, dynamic>.from(repaired);
    } catch (_) {
      // Nothing readable: the leaked part is still cut off.
    }
    return const {};
  }

  /// Model control tokens such as `<|"|>` or `<tool_call|>` left at the end.
  static final RegExp _tokens = RegExp(r'(?:\s*<\|?[a-z_"]+\|?>)+\s*$');

  /// Whitespace and the JSON punctuation that can trail a page.
  static final RegExp _tail = RegExp(r'[\s"\]},]+$');

  /// [page] without a trailing run of JSON punctuation that holds a `}`.
  ///
  /// Only a run with a closing brace counts: prose can end in `"` or `]`
  /// ("[Skill acquired]") but never in `}`. Quotes and brackets in the run
  /// that close one the paragraph opened are kept, so "\"Hello.\"}" keeps
  /// its closing quote. Nothing is removed when the Japanese [source] page
  /// itself ends in a brace.
  static String strip(String page, {String source = ''}) {
    page = page.replaceFirst(_tokens, '');
    final match = _tail.firstMatch(page);
    if (match == null) return page;
    final tail = match.group(0)!;
    final brace = tail.indexOf('}');
    if (brace < 0) return page;
    final trimmedSource = source.trimRight();
    if (trimmedSource.endsWith('}') || trimmedSource.endsWith('｝')) {
      return page;
    }

    // Only what comes before the first brace can belong to the text.
    return _keepClosers(
      page.substring(0, match.start),
      tail.substring(0, brace),
    );
  }

  /// [kept] with the quotes and brackets from [removed] that close one
  /// [kept] left open, in their order; everything else in [removed] goes.
  static String _keepClosers(String kept, String removed) {
    final out = StringBuffer(kept);
    var quotes = _count(kept, '"');
    var openBrackets = _count(kept, '[') - _count(kept, ']');
    for (final char in removed.split('')) {
      if (char == '"' && quotes.isOdd) {
        out.write(char);
        quotes++;
      } else if (char == ']' && openBrackets > 0) {
        out.write(char);
        openBrackets--;
      }
    }
    return out.toString();
  }

  static int _count(String text, String char) {
    var n = 0;
    for (var i = 0; i < text.length; i++) {
      if (text[i] == char) n++;
    }
    return n;
  }
}
