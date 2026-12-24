import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import '../presentation/reader_providers.dart';

/// Where the reader is in each book, carried between devices.
///
/// The reader keeps its place in the preferences, read at once when a book
/// opens ([ReaderPositionNotifier]); each move is also written to the
/// book's synced `reading_place`, with when it was made, so the library's
/// log takes it to the other devices. A place that comes from another
/// device and is newer than this device's goes into the preferences.
class ReadingPlaces {
  ReadingPlaces(this.db, this.prefs);

  final AppDatabase db;
  final SharedPreferences prefs;

  /// [position] as it travels: a chapter named by its local id (`c12`)
  /// goes by its number in the book, which is the same on every device.
  static String encode(
    ReaderPosition position,
    DateTime at, {
    int? chapterIndex,
  }) => jsonEncode({
    ...position.toJson(),
    'chapterIndex': ?chapterIndex,
    'at': at.millisecondsSinceEpoch,
  });

  /// The place in [raw] and when it was made, or null when it isn't one.
  /// The chapter is still as it travelled ([_localKey] makes it this
  /// device's).
  static (ReaderPosition, DateTime, int?)? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      final position = ReaderPosition.fromJson(json);
      final at = (json as Map)['at'];
      if (position == null || at is! num) return null;
      final index = json['chapterIndex'];
      return (
        position,
        DateTime.fromMillisecondsSinceEpoch(at.toInt()),
        index is num ? index.toInt() : null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<int?> _chapterIndexOf(String bookId, String key) async {
    if (!key.startsWith('c')) return null;
    final id = int.tryParse(key.substring(1));
    if (id == null) return null;
    final row = await db
        .customSelect(
          'SELECT chapter_index FROM chapters WHERE id = ? AND book_id = ?',
          variables: [Variable.withInt(id), Variable.withString(bookId)],
        )
        .getSingleOrNull();
    return row?.read<int>('chapter_index');
  }

  /// This device's key for the chapter numbered [index] in [bookId], or
  /// null when the chapter isn't here (the book isn't downloaded).
  Future<String?> _localKey(String bookId, int index) async {
    final row = await db
        .customSelect(
          'SELECT id FROM chapters WHERE book_id = ? AND chapter_index = ?',
          variables: [Variable.withString(bookId), Variable.withInt(index)],
        )
        .getSingleOrNull();
    final id = row?.read<int>('id');
    return id == null ? null : 'c$id';
  }

  /// Places waiting to be written, by book: page turns come every few
  /// seconds, and each write is a change the library's log keeps, so a
  /// book's place is written at most every [every], and when the reader
  /// closes ([flush]).
  static final _waiting = <String, (ReaderPosition, DateTime)>{};
  static final _timers = <String, Timer>{};
  static const every = Duration(minutes: 2);

  /// Records that the reader is at [position] in [bookId] now, soon.
  void storeSoon(String bookId, ReaderPosition position) {
    _waiting[bookId] = (position, DateTime.now());
    _timers[bookId] ??= Timer(every, () => flush(bookId));
  }

  /// Writes [bookId]'s waiting place now.
  Future<void> flush(String bookId) async {
    _timers.remove(bookId)?.cancel();
    final waiting = _waiting.remove(bookId);
    if (waiting == null) return;
    await store(bookId, waiting.$1, waiting.$2);
  }

  /// Records that the reader is at [position] in [bookId] now.
  Future<void> store(
    String bookId,
    ReaderPosition position,
    DateTime at,
  ) async =>
      db.customStatement('UPDATE books SET reading_place = ? WHERE id = ?', [
        encode(
          position,
          at,
          chapterIndex: await _chapterIndexOf(bookId, position.chapterKey),
        ),
        bookId,
      ]);

  /// Records how far into [bookId] the reader is: past every chapter before
  /// [key], and past that one too [atEnd] of it.
  Future<void> reached(String bookId, String key, {required bool atEnd}) async {
    final index = await _chapterIndexOf(bookId, key);
    if (index == null) return;
    await db.booksDao.setChaptersRead(bookId, atEnd ? index + 1 : index);
  }

  DateTime? _readAt(String bookId) {
    final ms = prefs.get(LastReadNotifier.keyFor(bookId));
    return ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
  }

  /// Takes [bookId]'s synced place when it is newer than this device's.
  /// Returns whether it did.
  Future<bool> take(String bookId) async {
    final row = await db
        .customSelect(
          'SELECT reading_place FROM books WHERE id = ?',
          variables: [Variable.withString(bookId)],
        )
        .getSingleOrNull();
    final place = decode(row?.readNullable<String>('reading_place'));
    if (place == null) return false;
    final (position, at, index) = place;
    final mine = _readAt(bookId);
    if (mine != null && !at.isAfter(mine)) return false;
    var here = position;
    if (index != null) {
      final key = await _localKey(bookId, index);
      // Taken once the book is downloaded here.
      if (key == null) return false;
      here = ReaderPosition(key, position.block, position.offset);
    }
    await prefs.setString(
      ReaderPositionNotifier.keyFor(bookId),
      jsonEncode(here.toJson()),
    );
    await prefs.setInt(
      LastReadNotifier.keyFor(bookId),
      at.millisecondsSinceEpoch,
    );
    return true;
  }

  /// The chapter [bookId] is read at, by its index: here, or on another
  /// device since. Null when it was not read.
  Future<int?> chapterAt(String bookId) async {
    final mine = prefs.getString(ReaderPositionNotifier.keyFor(bookId));
    int? here;
    if (mine != null) {
      try {
        final position = ReaderPosition.fromJson(jsonDecode(mine));
        if (position != null) {
          here = await _chapterIndexOf(bookId, position.chapterKey);
        }
      } on FormatException {
        // No place then.
      }
    }
    final row = await db
        .customSelect(
          'SELECT reading_place FROM books WHERE id = ?',
          variables: [Variable.withString(bookId)],
        )
        .getSingleOrNull();
    final synced = decode(row?.readNullable<String>('reading_place'));
    if (synced == null) return here;
    final readAt = _readAt(bookId);
    return here == null || readAt == null || synced.$2.isAfter(readAt)
        ? synced.$3 ?? here
        : here;
  }

  /// How much of [bookId], which is downloading, has come, and whether the
  /// chapter it is read at has: reading can go on from there then.
  Future<({int here, int listed, bool ready})> arrivedOf(String bookId) async =>
      db.paragraphsDao.arrivedOf(bookId, chapterIndex: await chapterAt(bookId));

  /// Gives the books read before places synced theirs, once sync starts.
  Future<void> backfill() async {
    final books = await db
        .customSelect('SELECT id FROM books WHERE reading_place IS NULL')
        .get();
    for (final row in books) {
      final bookId = row.read<String>('id');
      final raw = prefs.getString(ReaderPositionNotifier.keyFor(bookId));
      if (raw == null) continue;
      ReaderPosition? position;
      try {
        position = ReaderPosition.fromJson(jsonDecode(raw));
      } catch (_) {
        position = null;
      }
      if (position == null) continue;
      await store(bookId, position, _readAt(bookId) ?? DateTime(2026));
    }
  }
}
