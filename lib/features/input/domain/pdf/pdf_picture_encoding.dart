import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A picture as rows of blue, green, red and an unused byte per pixel.
class PdfBitmap {
  const PdfBitmap(this.width, this.height, this.bytes);

  final int width;
  final int height;
  final Uint8List bytes;

  /// Whether it is one colour all over: an empty page or a plain ground.
  bool get isBlank {
    for (var i = 4; i < bytes.length; i++) {
      if (i % 4 != 3 && (bytes[i] - bytes[i % 4]).abs() > 6) return false;
    }
    return true;
  }

  /// A PNG, or a JPEG where that is much smaller, as it is for a painting
  /// or a photo.
  ({String mediaType, Uint8List bytes}) encode() {
    final png = _png();
    if (png.length > 300000) {
      final jpg = img.encodeJpg(
        img.Image.fromBytes(width, height, bytes, format: img.Format.bgra),
        quality: 88,
      );
      if (jpg.length < png.length * 0.6) {
        return (mediaType: 'image/jpeg', bytes: Uint8List.fromList(jpg));
      }
    }
    return (mediaType: 'image/png', bytes: png);
  }

  Uint8List _png() {
    var gray = true;
    for (var i = 0; gray && i < bytes.length; i += 4) {
      gray = bytes[i] == bytes[i + 1] && bytes[i] == bytes[i + 2];
    }
    final channels = gray ? 1 : 3;
    final rowLength = width * channels;
    final rows = Uint8List((rowLength + 1) * height);
    var previous = Uint8List(rowLength);
    var row = Uint8List(rowLength);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final from = (y * width + x) * 4;
        for (var c = 0; c < channels; c++) {
          row[x * channels + c] = bytes[from + (gray ? 0 : 2 - c)];
        }
      }
      // Each row as its difference from the one above, which packs better.
      final to = y * (rowLength + 1);
      rows[to] = 2;
      for (var i = 0; i < rowLength; i++) {
        rows[to + 1 + i] = row[i] - previous[i];
      }
      (previous, row) = (row, previous);
    }
    final out = BytesBuilder()
      ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    void chunk(String type, List<int> data) {
      final body = [...type.codeUnits, ...data];
      out
        ..add(_uint32(data.length))
        ..add(body)
        ..add(_uint32(_crc(body)));
    }

    chunk('IHDR', [
      ..._uint32(width),
      ..._uint32(height),
      ...[8, gray ? 0 : 2, 0, 0, 0],
    ]);
    chunk('IDAT', zlib.encode(rows));
    chunk('IEND', const []);
    return out.takeBytes();
  }

  static List<int> _uint32(int value) =>
      (ByteData(4)..setUint32(0, value)).buffer.asUint8List();

  static final _crcTable = [
    for (var n = 0; n < 256; n++)
      () {
        var c = n;
        for (var k = 0; k < 8; k++) {
          c = c & 1 == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
        }
        return c;
      }(),
  ];

  static int _crc(List<int> data) {
    var c = 0xFFFFFFFF;
    for (final byte in data) {
      c = _crcTable[(c ^ byte) & 0xFF] ^ (c >> 8);
    }
    return c ^ 0xFFFFFFFF;
  }
}
