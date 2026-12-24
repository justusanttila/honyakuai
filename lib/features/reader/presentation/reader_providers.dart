import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/bookmarks_dao.dart';
import '../../../core/database/daos/paragraphs_dao.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';
import '../../books/data/book_image_store.dart';
import '../../paragraphs/data/chapter_texts.dart';
import '../../review/domain/translation_issue.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../data/reader_images.dart';
import '../data/reading_places.dart';
import '../domain/original_text.dart';
import '../domain/reader_book_builder.dart';
import '../domain/reader_bookmarks.dart';
import '../domain/reader_document.dart';

final _listingProvider = StreamProvider.autoDispose
    .family<List<ChapterListing>, String>((ref, bookId) {
      ref.watch(bookStructureRevisionProvider);
      return ref.watch(databaseProvider).paragraphsDao.watchListing(bookId);
    });

/// The open book as the reader lists it: its chapters without their text,
/// so a novel of thousands opens at once. Rebuilt when a chapter gets a
/// translation, title or flag, not for each paragraph saved. The text comes
/// chapter by chapter ([readerChapterProvider]).
final readerBookProvider = FutureProvider.autoDispose
    .family<ReaderBook, String>((ref, bookId) async {
      // Both watched before waiting, so neither is let go meanwhile.
      final listing = ref.watch(_listingProvider(bookId).future);
      final readAsIs = ref.watch(readAsIsProvider(bookId).future);
      final downloads = ref.watch(bookDownloadingProvider(bookId).future);
      final db = ref.watch(databaseProvider);
      final chapters = await listing;
      final original = await readAsIs;
      final downloading = await downloads;
      final book = await db.booksDao.getBook(bookId);
      final translatedTitle = original
          ? ''
          : book?.translatedTitle?.trim() ?? '';
      return buildReaderBook(
        title: translatedTitle.isNotEmpty ? translatedTitle : book?.title ?? '',
        listings: [
          for (final c in chapters)
            readerListing(c, original: original, downloading: downloading),
        ],
        original: original,
      );
    });

/// A chapter of the open book with its text as the reader shows it, again
/// when something of it changes, so edits and flags show at once. A change
/// elsewhere in the library leaves it alone.
final readerChapterProvider = StreamProvider.autoDispose
    .family<ReaderChapter, ({String bookId, int chapterId})>((ref, at) async* {
      final db = ref.watch(databaseProvider);
      final original = await ref.watch(readAsIsProvider(at.bookId).future);
      yield* db.paragraphsDao
          .watchText()
          .asyncMap(
            (_) async => (
              chapter: await db.chaptersDao.getChapter(at.chapterId),
              rows: await db.paragraphsDao.rowsOf(at.chapterId),
              flags: [
                for (final note in await db.paragraphsDao.notesOf(at.chapterId))
                  if (note.code == readerFlagCode) note,
              ],
            ),
          )
          .distinct(
            (a, b) =>
                a.chapter == b.chapter &&
                listEquals(a.rows, b.rows) &&
                listEquals(a.flags, b.flags),
          )
          .where((stored) => stored.chapter != null)
          .map((stored) {
            final c = stored.chapter!;
            final text = chapterTextOf(c, stored.rows);
            return buildReaderChapter(
              ReaderSourceChapter(
                id: c.id,
                title: c.title,
                // A book read as is shows its chapters' own titles.
                translatedTitle: original ? '' : c.translatedTitle,
                sourceHref: c.sourceHref,
                imageRefs: _imageRefs(c.imageRefs),
                sourceUrl: c.sourceUrl,
                number: c.chapterIndex + 1,
                suggestedTitle: original ? null : c.suggestedTitle,
                paragraphs: (original ? originalText(text) : text).paragraphs,
                flagged: {
                  for (final flag in issuesFrom(text, stored.flags))
                    ?flag.alias,
                },
              ),
            );
          });
    });

final _storedBookmarksProvider = StreamProvider.autoDispose
    .family<List<PlacedBookmark>, String>(
      (ref, bookId) =>
          ref.watch(databaseProvider).bookmarksDao.watchBookmarks(bookId),
    );

/// The open book's bookmarks, in its order.
final readerBookmarksProvider = Provider.autoDispose
    .family<List<ReaderBookmark>, String>((ref, bookId) {
      final book = ref.watch(readerBookProvider(bookId)).value;
      final stored = ref.watch(_storedBookmarksProvider(bookId)).value;
      if (book == null || stored == null) return const [];
      return placeBookmarks(book, stored);
    });

/// Whether a book is read as is (in its own language, untranslated).
/// Changes only when that does, so the reader isn't rebuilt for other
/// changes to the book.
final readAsIsProvider = StreamProvider.autoDispose.family<bool, String>(
  (ref, bookId) => ref
      .watch(databaseProvider)
      .booksDao
      .watchBook(bookId)
      .map((book) => book?.readAsIs ?? false)
      .distinct(),
);

/// Whether a book's chapters are still coming from the cloud.
final bookDownloadingProvider = StreamProvider.autoDispose.family<bool, String>(
  (ref, bookId) => ref
      .watch(databaseProvider)
      .booksDao
      .watchBook(bookId)
      .map((book) => book?.downloadState != null)
      .distinct(),
);

/// How much of a book that is downloading has come ([ReadingPlaces.arrivedOf]).
final bookArrivedProvider = StreamProvider.autoDispose
    .family<({int here, int listed, bool ready}), String>((ref, bookId) {
      // The place another device left is taken when its chapter is listed.
      ref.watch(readerPositionProvider(bookId));
      final db = ref.watch(databaseProvider);
      final places = ReadingPlaces(db, ref.watch(sharedPreferencesProvider));
      return db.paragraphsDao
          .watchText()
          .asyncMap((_) => places.arrivedOf(bookId))
          .distinct();
    });

/// A chapter whose stored image list can't be read opens without its
/// pictures; the log says which list was unreadable.
List<String> _imageRefs(String json) {
  if (json.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(json);
    if (decoded is List) return [for (final r in decoded) r.toString()];
  } catch (e) {
    AppLogger().w(
      'Unreadable image refs on a chapter, showing it without '
      'pictures: $json',
      error: e,
    );
  }
  return const [];
}

/// Pictures of the open book.
final readerImageLoaderProvider = Provider.autoDispose
    .family<ReaderImageLoader, String>((ref, bookId) {
      final store = ref.watch(bookImageStoreProvider);
      return ReaderImageLoader(
        cacheDirectory: _imageCache,
        stored: (path) => store.find(bookId, path),
        storedWeb: (url) => store.findWeb(bookId, url),
        keepWeb: (url, bytes) => store.keepWebPicture(bookId, url, bytes),
      );
    });

Future<Directory?> _imageCache() async {
  try {
    final support = await databaseFolder();
    return Directory(p.join(support.path, 'reader_images'));
  } catch (_) {
    return null;
  }
}

/// Where the reader is in a book: a chapter, a block in it, and an offset
/// into that block's text.
class ReaderPosition {
  const ReaderPosition(this.chapterKey, this.block, this.offset);

  final String chapterKey;
  final int block;
  final int offset;

  Map<String, Object> toJson() => {
    'chapter': chapterKey,
    'block': block,
    'offset': offset,
  };

  static ReaderPosition? fromJson(Object? json) {
    if (json is! Map) return null;
    final chapter = json['chapter'];
    if (chapter is! String) return null;
    return ReaderPosition(
      chapter,
      (json['block'] as num?)?.toInt() ?? 0,
      (json['offset'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReaderPosition &&
      other.chapterKey == chapterKey &&
      other.block == block &&
      other.offset == offset;

  @override
  int get hashCode => Object.hash(chapterKey, block, offset);
}

class ReaderPositionNotifier extends StateNotifier<ReaderPosition?> {
  ReaderPositionNotifier(this._prefs, this._bookId, {this.onSaved})
    : super(_read(_prefs, _bookId));

  final SharedPreferences _prefs;
  final String _bookId;

  /// Called with the place after each move that counts as reading.
  final void Function(ReaderPosition position)? onSaved;

  static String keyFor(String bookId) => 'reader_position_$bookId';

  static ReaderPosition? _read(SharedPreferences prefs, String bookId) {
    final raw = prefs.getString(keyFor(bookId));
    if (raw == null) return null;
    try {
      return ReaderPosition.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  /// Keeps [position]. Without [read] the book was only opened, or a place
  /// in it jumped to; the first page a book opens on never counts as read.
  void save(ReaderPosition position, {bool read = true}) {
    if (position == state) return;
    final moved = state != null;
    state = position;
    _prefs.setString(keyFor(_bookId), jsonEncode(position.toJson()));
    if (read && moved) onSaved?.call(position);
  }
}

/// The saved reading position of each book.
final readerPositionProvider =
    StateNotifierProvider.family<
      ReaderPositionNotifier,
      ReaderPosition?,
      String
    >(
      (ref, bookId) => ReaderPositionNotifier(
        ref.watch(sharedPreferencesProvider),
        bookId,
        onSaved: (position) {
          ref.read(lastReadProvider.notifier).markRead(bookId);
          // The synced copy, for the account's other devices. They take it
          // as the time the book was read, so a book only opened sends none.
          ReadingPlaces(
            ref.read(databaseProvider),
            ref.read(sharedPreferencesProvider),
          ).storeSoon(bookId, position);
        },
      ),
    );

/// When each book was last read: stamped as pages turn, not when a book or
/// its reader is only opened, so looking into another book leaves the one
/// being read where it was. Kept in prefs as `reader_read_at_<bookId>` (milliseconds).
class LastReadNotifier extends StateNotifier<Map<String, DateTime>> {
  LastReadNotifier(this._prefs, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      super(_readAll(_prefs));

  final SharedPreferences _prefs;
  final DateTime Function() _clock;

  static const prefix = 'reader_read_at_';
  static String keyFor(String bookId) => '$prefix$bookId';

  static Map<String, DateTime> _readAll(SharedPreferences prefs) => {
    for (final key in prefs.getKeys())
      if (key.startsWith(prefix))
        if (prefs.get(key) case final int ms)
          key.substring(prefix.length): DateTime.fromMillisecondsSinceEpoch(ms),
  };

  void markRead(String bookId) {
    final now = _clock();
    final before = state[bookId];
    // Page turns come quickly; a stamp a few seconds old is fresh enough.
    if (before != null && now.difference(before).inSeconds.abs() < 5) return;
    state = {...state, bookId: now};
    _prefs.setInt(keyFor(bookId), now.millisecondsSinceEpoch);
  }
}

final lastReadProvider =
    StateNotifierProvider<LastReadNotifier, Map<String, DateTime>>(
      (ref) => LastReadNotifier(ref.watch(sharedPreferencesProvider)),
    );
