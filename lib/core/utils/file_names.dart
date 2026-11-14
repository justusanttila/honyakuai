import 'dart:convert';

/// The longest file name, in UTF-8 bytes, that exports suggest.
///
/// Most file systems allow 255 bytes for one name, but a Japanese title
/// takes three bytes a character, phones add " (1)" for duplicates, and
/// Windows also limits the whole path. 120 bytes leaves room for all of it:
/// about 40 Japanese characters or 120 Latin ones.
const maxFileNameBytes = 120;

final _invalid = RegExp(r'[<>:"/\\|?*]');
final _control = RegExp(r'[\x00-\x1F\x7F]');
final _spaces = RegExp(r'\s+');
final _reserved = RegExp(
  r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])$',
  caseSensitive: false,
);

/// Turns [name] into a file name that every platform accepts:
/// `<name><suffix>.<extension>`, at most [maxBytes] UTF-8 bytes.
///
/// Characters that file systems refuse become `_`, line breaks and other
/// control characters become spaces, and a name too long is cut at a whole
/// character. The [suffix] (such as a chapter range) is kept whole; only
/// [name] is shortened. An empty name becomes [fallback].
String safeFileName(
  String name, {
  required String extension,
  String suffix = '',
  String fallback = 'export',
  int maxBytes = maxFileNameBytes,
}) {
  final ext = extension.isEmpty ? '' : '.$extension';
  final tail = suffix.replaceAll(_control, ' ').replaceAll(_invalid, '_');
  final budget = maxBytes - utf8.encode('$tail$ext').length;

  var base = _trimEnds(_truncate(_clean(name), budget));
  if (base.isEmpty) base = _truncate(fallback, budget);
  if (_reserved.hasMatch(base)) base = '${base}_';
  return '$base$tail$ext';
}

String _clean(String s) => s
    .replaceAll(_control, ' ')
    .replaceAll(_invalid, '_')
    .replaceAll(_spaces, ' ')
    .trim();

/// Drops leading dots (hidden files) and trailing dots and spaces, which
/// Windows silently strips.
String _trimEnds(String s) =>
    s.replaceFirst(RegExp(r'^[.\s]+'), '').replaceFirst(RegExp(r'[.\s]+$'), '');

/// Keeps as many whole characters of [s] as fit in [maxBytes] UTF-8 bytes.
String _truncate(String s, int maxBytes) {
  if (maxBytes <= 0) return '';
  if (utf8.encode(s).length <= maxBytes) return s;
  final out = StringBuffer();
  var used = 0;
  for (final rune in s.runes) {
    final char = String.fromCharCode(rune);
    final size = utf8.encode(char).length;
    if (used + size > maxBytes) break;
    out.write(char);
    used += size;
  }
  return out.toString();
}
