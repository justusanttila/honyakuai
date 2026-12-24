import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'legacy_charset_tables.dart';

/// Reads a text file's bytes whatever encoding it was saved in.
///
/// New files are UTF-8, but much of what people keep is older: Japanese
/// novels in Shift_JIS or EUC-JP, Chinese ones in GBK or Big5, Korean ones
/// in EUC-KR, Western ones in a Windows code page. A text file doesn't say
/// which, so it is told from the bytes: each encoding puts its language's
/// commonest characters in places the others seldom use.
String decodeText(Uint8List bytes) {
  if (_startsWith(bytes, const [0xEF, 0xBB, 0xBF])) {
    return utf8.decode(Uint8List.sublistView(bytes, 3), allowMalformed: true);
  }
  if (_startsWith(bytes, const [0xFF, 0xFE])) {
    return _utf16(bytes, 2, Endian.little);
  }
  if (_startsWith(bytes, const [0xFE, 0xFF])) {
    return _utf16(bytes, 2, Endian.big);
  }
  if (_utf16Endian(bytes) case final endian?) return _utf16(bytes, 0, endian);
  try {
    return utf8.decode(bytes);
  } on FormatException {
    // Not UTF-8, or UTF-8 with a damaged spot.
  }
  final lenient = utf8.decode(bytes, allowMalformed: true);
  if (_broken(lenient) < 0.01) return lenient;
  return switch (_guess(bytes)) {
    _Charset.shiftJis => _doubleByte(bytes, shiftJisTable, halfKana: true),
    _Charset.eucJp => _eucJp(bytes),
    _Charset.gbk => _doubleByte(bytes, gbkTable),
    _Charset.big5 => _doubleByte(bytes, big5Table),
    _Charset.korean => _doubleByte(bytes, koreanTable),
    _Charset.cyrillic => _singleByte(bytes, _cp1251),
    _Charset.western => _singleByte(bytes, _cp1252),
  };
}

enum _Charset { shiftJis, eucJp, gbk, big5, korean, cyrillic, western }

bool _startsWith(Uint8List bytes, List<int> mark) {
  if (bytes.length < mark.length) return false;
  for (var i = 0; i < mark.length; i++) {
    if (bytes[i] != mark[i]) return false;
  }
  return true;
}

/// How much of [text]'s characters beyond ASCII could not be read.
double _broken(String text) {
  var bad = 0;
  var all = 0;
  for (final unit in text.codeUnits) {
    if (unit < 0x80) continue;
    all++;
    if (unit == 0xFFFD) bad++;
  }
  return all == 0 ? 0 : bad / all;
}

String _utf16(Uint8List bytes, int start, Endian endian) {
  final data = ByteData.sublistView(bytes, start);
  return String.fromCharCodes([
    for (var i = 0; i + 1 < data.lengthInBytes; i += 2)
      data.getUint16(i, endian),
  ]);
}

/// UTF-16 without its mark, told by its line ends and spaces. Text in any
/// other encoding has no zero bytes.
Endian? _utf16Endian(Uint8List bytes) {
  var little = 0;
  var big = 0;
  bool isPlain(int b) => b == 0x0A || b == 0x0D || b == 0x20;
  for (var i = 0; i + 1 < bytes.length; i += 2) {
    if (bytes[i + 1] == 0 && isPlain(bytes[i])) little++;
    if (bytes[i] == 0 && isPlain(bytes[i + 1])) big++;
  }
  if (little == big) return null;
  return little > big ? Endian.little : Endian.big;
}

/// Which older encoding [bytes] are in.
_Charset _guess(Uint8List bytes) {
  // Shift_JIS puts hiragana at 82 9F to 82 F1, and nothing else does so
  // in quantity; it can't be read in pairs like the others, as its
  // half-width katakana are single bytes.
  var sjisKana = 0;
  var sjisChars = 0;
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    if (b < 0x80) continue;
    sjisChars++;
    if (b >= 0xA1 && b <= 0xDF || i + 1 >= bytes.length) continue;
    final next = bytes[++i];
    if (b == 0x82 && next >= 0x9F && next <= 0xF1) sjisKana++;
  }

  var pairs = 0;
  var lone = 0;
  var highTrail = 0;
  var eucKana = 0;
  var hangul = 0;
  var hanzi = 0;
  var cyrillic = 0;
  for (final b in bytes) {
    if (b >= 0xC0) cyrillic++;
  }
  var high = 0;
  for (final b in bytes) {
    if (b >= 0x80) high++;
  }
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    if (b < 0x80) continue;
    final next = i + 1 < bytes.length ? bytes[i + 1] : 0;
    if (b == 0x80 || b == 0xFF || next < 0x40 || next == 0x7F) {
      lone++;
      continue;
    }
    i++;
    pairs++;
    if (next < 0x80) continue;
    if (next >= 0xA1) {
      highTrail++;
      if (b == 0xA4 || b == 0xA5) eucKana++;
      if (b >= 0xB0 && b <= 0xC8) hangul++;
      if (b >= 0xB0 && b <= 0xF7) hanzi++;
    }
  }

  if (sjisChars > 0 && sjisKana / sjisChars > 0.15) return _Charset.shiftJis;
  // An accented letter stands alone between plain ones, or its "pair" is
  // the letter after it.
  final ascii = bytes.length - high;
  if (pairs == 0 || lone > pairs * 0.2 || high < ascii * 0.2) {
    return cyrillic > high * 0.9 && high > ascii
        ? _Charset.cyrillic
        : _Charset.western;
  }
  if (highTrail > pairs * 0.95) {
    if (eucKana > pairs * 0.15) return _Charset.eucJp;
    // The Hangul are at B0 to C8, where Chinese has only the first half of
    // its common characters.
    if (hanzi > 0 && hangul > hanzi * 0.9) return _Charset.korean;
    // In Russian nearly every byte is a small letter, E0 and up, which as
    // lead bytes are rare Chinese characters.
    final small = bytes.where((b) => b >= 0xE0).length;
    if (small > high * 0.7) return _Charset.cyrillic;
    return _Charset.gbk;
  }
  return _Charset.big5;
}

const _missing = 0xFFFD;

/// The characters of [packed] (see tool/make_charset_tables.py).
Uint16List _unpack(String packed) {
  final raw = zlib.decode(base64.decode(packed));
  final units = Uint16List(raw.length ~/ 2);
  var last = 0;
  for (var i = 0; i < units.length; i++) {
    last = (last + raw[i * 2] + (raw[i * 2 + 1] << 8)) & 0xFFFF;
    units[i] = last;
  }
  return units;
}

int _lookUp(Uint16List table, int lead, int trail) {
  if (lead < 0x81 || lead > 0xFE || trail < 0x40 || trail > 0xFE) return 0;
  return table[(lead - 0x81) * 0xBF + trail - 0x40];
}

String _doubleByte(Uint8List bytes, String packed, {bool halfKana = false}) {
  final table = _unpack(packed);
  final out = <int>[];
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    if (b < 0x80) {
      out.add(b);
    } else if (halfKana && b >= 0xA1 && b <= 0xDF) {
      out.add(0xFF61 + b - 0xA1);
    } else {
      final char = i + 1 < bytes.length ? _lookUp(table, b, bytes[i + 1]) : 0;
      out.add(char == 0 ? _missing : char);
      // A broken character doesn't take a line end or letter with it.
      if (char != 0 || i + 1 < bytes.length && bytes[i + 1] >= 0x80) i++;
    }
  }
  return String.fromCharCodes(out);
}

/// EUC-JP has the characters of Shift_JIS in the same order, at other
/// bytes.
String _eucJp(Uint8List bytes) {
  final table = _unpack(shiftJisTable);
  final out = <int>[];
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    if (b < 0x80) {
      out.add(b);
      continue;
    }
    if (b == 0x8E && i + 1 < bytes.length) {
      out.add(0xFF61 + bytes[++i] - 0xA1);
      continue;
    }
    if (b == 0x8F) {
      // The rare characters of JIS X 0212, which Shift_JIS doesn't have.
      out.add(_missing);
      i += 2;
      continue;
    }
    if (b < 0xA1 || i + 1 >= bytes.length || bytes[i + 1] < 0xA1) {
      out.add(_missing);
      continue;
    }
    final row = b - 0xA1;
    final cell = bytes[++i] - 0xA1;
    final lead = (row >> 1) + (row < 62 ? 0x81 : 0xC1);
    final trail = row.isEven ? cell + (cell < 63 ? 0x40 : 0x41) : cell + 0x9F;
    final char = _lookUp(table, lead, trail);
    out.add(char == 0 ? _missing : char);
  }
  return String.fromCharCodes(out);
}

String _singleByte(Uint8List bytes, String upper) => String.fromCharCodes([
  for (final b in bytes)
    if (b < 0x80) b else upper.codeUnitAt(b - 0x80),
]);

/// Bytes 80 to FF of the Windows code pages for Western Europe and
/// Russian.
final _cp1252 =
    '€\uFFFD‚ƒ„…†‡ˆ‰Š‹Œ\uFFFDŽ\uFFFD\uFFFD‘’“”•–—˜™š›œ\uFFFDžŸ'
    '${String.fromCharCodes([for (var c = 0xA0; c <= 0xFF; c++) c])}';
final _cp1251 =
    'ЂЃ‚ѓ„…†‡€‰Љ‹ЊЌЋЏђ‘’“”•–—\uFFFD™љ›њќћџ'
    '\u00A0ЎўЈ¤Ґ¦§Ё©Є«¬\u00AD®Ї°±Ііґµ¶·ё№є»јЅѕї'
    '${String.fromCharCodes([for (var c = 0x410; c <= 0x44F; c++) c])}';
