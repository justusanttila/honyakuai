import 'dart:convert';

/// Reads JSON whose strings hold quotation marks the model forgot to
/// escape, as in `"p0": "He said "come here" and left."`.
///
/// A general JSON repair ends the string at the first such mark, which cuts
/// the text there without anyone noticing. Here a mark ends a string only
/// where JSON can go on after it.
abstract final class JsonQuotes {
  /// The object in [json] with its strings whole, or null when it can't be
  /// read that way.
  static Map<String, dynamic>? decode(String json) {
    try {
      final decoded = jsonDecode(escape(json));
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  /// [json] with the quotation marks and line breaks inside its strings
  /// escaped.
  static String escape(String json) {
    final out = StringBuffer();
    // The objects and arrays open around the character read.
    final open = <String>[];
    var inString = false;
    var isKey = false;
    var expectsKey = false;
    for (var i = 0; i < json.length; i++) {
      final char = json[i];
      if (!inString) {
        switch (char) {
          case '{':
            open.add(char);
            expectsKey = true;
          case '[':
            open.add(char);
            expectsKey = false;
          case '}' || ']':
            if (open.isNotEmpty) open.removeLast();
          case ',':
            expectsKey = open.lastOrNull == '{';
          case ':':
            expectsKey = false;
          case '"':
            inString = true;
            isKey = expectsKey;
        }
        out.write(char);
        continue;
      }
      if (char == r'\' && i + 1 < json.length) {
        out.write(char);
        out.write(json[++i]);
      } else if (char == '"') {
        if (_ends(json, i + 1, isKey: isKey, inObject: open.last == '{')) {
          inString = false;
          out.write(char);
        } else {
          out.write(r'\"');
        }
      } else if (char == '\n') {
        out.write(r'\n');
      } else if (char == '\r') {
        out.write(r'\r');
      } else if (char == '\t') {
        out.write(r'\t');
      } else {
        out.write(char);
      }
    }
    return out.toString();
  }

  static final _afterKey = RegExp(r'\s*:');
  static final _afterValue = RegExp(r'\s*(?:$|[}\]]\s*(?:$|[,}\]]))');
  static final _nextKey = RegExp(r'\s*,\s*"[^"\\\n]{1,60}"\s*:');
  static final _nextItem = RegExp(
    r'\s*,\s*(?:["{\[]|-?\d+(?:\.\d+)?\s*[,\]]|(?:true|false|null)\b)',
  );

  /// Whether a string can end right before [at].
  static bool _ends(
    String json,
    int at, {
    required bool isKey,
    required bool inObject,
  }) {
    if (isKey) return _afterKey.matchAsPrefix(json, at) != null;
    return _afterValue.matchAsPrefix(json, at) != null ||
        (inObject ? _nextKey : _nextItem).matchAsPrefix(json, at) != null;
  }
}
