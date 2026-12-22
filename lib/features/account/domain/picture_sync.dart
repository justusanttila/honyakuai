import 'package:drift/drift.dart';
import 'package:encrypted_sync/cloud/cloud_services.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';

import '../../../core/database/app_database.dart';
import '../../../services/app_logger.dart';
import '../../books/data/book_image_store.dart';
import 'book_row_log.dart';
import 'library_names.dart';

/// Sends and fetches the bytes of books' pictures, which travel apart from
/// the rows: a `book_images` row syncs with its book and names the picture
/// by its hash; the bytes go to the cloud's file store once, sealed with
/// the book's key, under a name made from the hash ([LibraryNames]).
///
/// Run after a round of rows. Each picture this device has and hasn't sent
/// goes up; each picture a row names and this device lacks comes down, if
/// another device sent it yet, and so does the cover of every book in the
/// library, downloaded here or not. One that fails is tried again next
/// round.
class PictureSync {
  PictureSync({
    required this.db,
    required this.files,
    required this.log,
    required this.names,
    required this.store,
    this.live = const {},
  });

  final AppDatabase db;

  /// The sealing file store.
  final CloudFileStore files;
  final BookRowLog log;
  final LibraryNames names;
  final BookImageStore store;

  /// The ids of the account's scripts, as the round found them: a book no
  /// device has moved to its new log yet has its pictures with the old one.
  final Set<String> live;

  /// The pictures this device has sent, by book and hash. Kept beside the
  /// sync bookkeeping, outside the app's own tables.
  static const _sentTable =
      'CREATE TABLE IF NOT EXISTS sync_sent_pictures ('
      'book_id TEXT NOT NULL, sha256 TEXT NOT NULL, '
      'PRIMARY KEY (book_id, sha256)) WITHOUT ROWID';

  /// Sends and fetches what is due. Returns how many pictures came down.
  /// A cloud that can't be reached ends the step: the next round goes on.
  Future<int> run() async {
    await db.customStatement(_sentTable);
    await _send();
    return _fetch();
  }

  /// The pictures of synced books this device hasn't sent, by book and
  /// hash, once each.
  Future<List<({String book, String hash})>> _unsent() async {
    final rows = await db
        .customSelect(
          'SELECT DISTINCT i.book_id AS book, i.sha256 AS hash '
          'FROM book_images i '
          "JOIN sync_rows r ON r.tbl = 'books' AND r.uid = i.book_id "
          'WHERE NOT EXISTS (SELECT 1 FROM '
          'sync_sent_pictures s WHERE s.book_id = i.book_id '
          'AND s.sha256 = i.sha256) ORDER BY i.book_id',
        )
        .get();
    return [
      for (final row in rows)
        (book: row.read<String>('book'), hash: row.read<String>('hash')),
    ];
  }

  Future<void> _send() async {
    for (final picture in await _unsent()) {
      final bytes = await store.bytesOfHash(picture.hash);
      // Not here yet (it comes from another device): nothing to send.
      if (bytes == null) continue;
      try {
        final script = await log.join(picture.book);
        await files.putFile(
          script,
          await names.pictureName(picture.hash),
          bytes,
        );
      } on CloudUnavailable {
        rethrow;
      } on CloudFull catch (e) {
        // The account's space is past where pictures stop: the rest would
        // be refused too. They go once there is room; the rows still sync.
        AppLogger().w('Pictures wait for room in the cloud: $e');
        return;
      } on CloudException catch (e) {
        // The book deleted meanwhile, say: the rows still sync.
        AppLogger().w('Could not send a picture of ${picture.book}: $e');
        continue;
      }
      await _markSent(picture.book, picture.hash);
    }
  }

  Future<int> _fetch() async {
    var fetched = 0;
    // The books' pictures, and the covers of books only in the cloud,
    // whose pictures aren't here.
    final missing = await db
        .customSelect(
          'SELECT DISTINCT i.book_id AS book, i.sha256 AS hash '
          'FROM book_images i '
          "JOIN sync_rows r ON r.tbl = 'books' AND r.uid = i.book_id "
          'UNION SELECT b.id AS book, b.cover_sha256 AS hash FROM books b '
          "JOIN sync_rows r ON r.tbl = 'books' AND r.uid = b.id "
          'WHERE b.cover_sha256 IS NOT NULL',
        )
        .get();
    for (final row in missing) {
      final book = row.read<String>('book');
      final hash = row.read<String>('hash');
      if (await store.hasBytes(hash)) continue;
      Uint8List? bytes;
      var fromOld = false;
      try {
        final name = await names.pictureName(hash);
        final old = await names.oldScriptOf(book);
        final hasOld = live.contains(old);
        // Joining makes the script, and a book is moved by the first device
        // that finds none.
        if (!hasOld || live.contains(await names.scriptOf(book))) {
          bytes = await files.getFile(await log.join(book), name);
        }
        if (bytes == null && hasOld) {
          bytes = await files.getFile(old, name);
          fromOld = true;
        }
      } on CloudUnavailable {
        rethrow;
      } on CloudException catch (e) {
        AppLogger().w('Could not fetch a picture of $book: $e');
        continue;
      }
      // Not sent yet by the device that has it.
      if (bytes == null) continue;
      if (await store.keepSynced(hash, bytes)) {
        // It is in the cloud already: nothing to send back.
        if (!fromOld) await _markSent(book, hash);
        fetched++;
      } else {
        AppLogger().w('A picture of $book came damaged; skipped');
      }
    }
    return fetched;
  }

  /// Whether every picture of [bookId] is with its log in the cloud.
  Future<bool> allSent(String bookId) async =>
      (await _unsent()).every((picture) => picture.book != bookId);

  Future<void> _markSent(String book, String hash) => db.customStatement(
    'INSERT OR IGNORE INTO sync_sent_pictures (book_id, sha256) VALUES (?, ?)',
    [book, hash],
  );
}
