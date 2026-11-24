import 'dart:convert';

/// A tool call the model wrote into its reply as text instead of calling
/// the tool, such as `<submit_results>{...}</submit_results>`, a fenced
/// JSON block, or `{"name": "submit_results", "arguments": {...}}`.
class WrittenToolCall {
  const WrittenToolCall({required this.arguments, required this.rest});

  /// The call's arguments, or null when the block was there but could not
  /// be read (cut off, or not valid JSON).
  final Map<String, dynamic>? arguments;

  /// The reply without the block, for the reader.
  final String rest;

  /// Finds a written call of [toolName] in [text]. A bare JSON object counts
  /// when [looksLikeArguments] accepts it (for example, it has `results`).
  static WrittenToolCall? find(
    String text,
    String toolName, {
    required bool Function(Map<String, dynamic> object) looksLikeArguments,
  }) {
    if (!text.contains('{') && !text.contains('<$toolName')) return null;
    for (
      var start = text.indexOf('{');
      start >= 0;
      start = text.indexOf('{', start + 1)
    ) {
      final end = _objectEnd(text, start);
      if (end == null) continue;
      final Object? decoded;
      try {
        decoded = jsonDecode(text.substring(start, end));
      } on FormatException {
        continue;
      }
      if (decoded is! Map<String, dynamic>) continue;
      final arguments = _argumentsOf(decoded, toolName, looksLikeArguments);
      if (arguments == null) continue;
      final (from, to) = _withWrapper(text, start, end);
      return WrittenToolCall(
        arguments: arguments,
        rest: _join(text.substring(0, from), text.substring(to)),
      );
    }
    // The tag is there but nothing in it could be read: hide it anyway.
    final open = RegExp('<\\s*$toolName\\b[^<>]*>').firstMatch(text);
    if (open == null) return null;
    final close = RegExp(
      '<\\s*/\\s*$toolName\\s*>',
    ).firstMatch(text.substring(open.end));
    final to = close == null ? text.length : open.end + close.end;
    return WrittenToolCall(
      arguments: null,
      rest: _join(text.substring(0, open.start), text.substring(to)),
    );
  }

  static Map<String, dynamic>? _argumentsOf(
    Map<String, dynamic> object,
    String toolName,
    bool Function(Map<String, dynamic>) looksLikeArguments,
  ) {
    if (object['name'] == toolName) {
      for (final key in const ['arguments', 'parameters', 'input', 'args']) {
        var value = object[key];
        if (value is String) {
          try {
            value = jsonDecode(value);
          } on FormatException {
            continue;
          }
        }
        if (value is Map<String, dynamic>) return value;
      }
    }
    return looksLikeArguments(object) ? object : null;
  }

  /// Where the JSON object starting at [start] ends (exclusive), or null
  /// when its braces never close.
  static int? _objectEnd(String text, int start) {
    var depth = 0;
    var inString = false;
    for (var i = start; i < text.length; i++) {
      final c = text[i];
      if (inString) {
        if (c == '\\') {
          i++;
        } else if (c == '"') {
          inString = false;
        }
        continue;
      }
      if (c == '"') {
        inString = true;
      } else if (c == '{') {
        depth++;
      } else if (c == '}') {
        depth--;
        if (depth == 0) return i + 1;
      }
    }
    return null;
  }

  /// Widens the object's span to the tag pair or code fence around it.
  static (int, int) _withWrapper(String text, int start, int end) {
    final before = text.substring(0, start);
    final after = text.substring(end);
    final open = RegExp(
      r'(?:<\s*([\w-]+)[^<>]*>|```[\w-]*)\s*$',
    ).firstMatch(before);
    if (open == null) return (start, end);
    final tag = open.group(1);
    final close = tag == null
        ? RegExp(r'^\s*```').firstMatch(after)
        : RegExp('^\\s*<\\s*/\\s*${RegExp.escape(tag)}\\s*>').firstMatch(after);
    if (close == null) return (start, end);
    return (open.start, end + close.end);
  }

  static String _join(String before, String after) =>
      '${before.trimRight()}\n\n${after.trimLeft()}'
          .replaceAll(RegExp(r'\n{3,}'), '\n\n')
          .trim();
}
