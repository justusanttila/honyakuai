import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypted_sync/crypto/encrypted_cloud.dart';

/// The names HonyakuAI's books and pictures go by on the server: made from
/// the book's id or the picture's hash with a secret every device of the
/// account shares (the first version of the library's key), so they are
/// the same on every device and say nothing to the server about which
/// books or pictures they are.
///
/// A book's id names it in the app (`syosetu-n9669bk`); on the server it is
/// a script whose id is a UUID made from it here, and whose title, sealed,
/// is the book's id, so another device listing the library finds it.
class LibraryNames {
  LibraryNames(this.keys, this.libraryId);

  final ContentKeys keys;

  /// The account's library project.
  final String libraryId;

  Uint8List? _secret;

  /// The shared secret: version 1 of the library's key, which stays
  /// readable when the key changes, so the names never do. Made by the
  /// first device to claim the library.
  Future<Uint8List> _key() async {
    if (_secret case final secret?) return secret;
    await keys.projectWriteKey(libraryId);
    return _secret = await keys.projectReadKey(libraryId, 1);
  }

  Future<List<int>> _mac(String purpose, String value) async =>
      Hmac(sha256, await _key()).convert(utf8.encode('$purpose:$value')).bytes;

  /// The script id of book [bookId].
  Future<String> scriptOf(String bookId) async =>
      uuidFrom(await _mac('paragraphs', bookId));

  /// The script that held [bookId] when books synced in batches, before
  /// each paragraph was a row (database version 27). Builds from then only
  /// know this one, so nothing they write reaches the book's new log.
  Future<String> oldScriptOf(String bookId) async =>
      uuidFrom(await _mac('book', bookId));

  /// The file name of the picture whose bytes hash to [sha256].
  Future<String> pictureName(String sha256) async {
    final mac = await _mac('picture', sha256);
    return [for (final b in mac) b.toRadixString(16).padLeft(2, '0')].join();
  }

  /// A version 8 (custom) UUID from the first 16 of [bytes].
  static String uuidFrom(List<int> bytes) {
    final b = List<int>.of(bytes.take(16));
    b[6] = (b[6] & 0x0f) | 0x80;
    b[8] = (b[8] & 0x3f) | 0x80;
    final hex = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
