import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';
import '../../books/data/book_image_store.dart';
import '../../input/presentation/scene_gaps_provider.dart';
import '../../review/domain/review_repository.dart';
import '../../review/presentation/review_providers.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../data/reader_images.dart';
import '../data/reading_places.dart';
import '../domain/original_text.dart';
import '../domain/reader_book_builder.dart';
import '../domain/reader_document.dart';

/// The open book as the reader shows it. Rebuilt when a batch changes,
/// so edits and flags show at once, and when chapters or their titles
/// change.
final readerBookProvider = FutureProvider.autoDispose
    .family<ReaderBook, String>((ref, bookId) async {
      ref.watch(bookStructureRevisionProvider);
      // An older web novel import gets its scene breaks first.
      await ref.watch(sceneGapsProvider(bookId).future);
      final batches = await ref.watch(reviewBatchesProvider(bookId).future);
      final original = await ref.watch(readAsIsProvider(bookId).future);
      final db = ref.watch(databaseProvider);
      final book = await db.booksDao.getBook(bookId);
      final chapterRows = await db.chaptersDao.getChaptersByBook(bookId);
      final chapters = {
        for (final c in chapterRows)
          c.id: ReaderSourceChapter(
            id: c.id,
            title: c.title,
            // A book read as is shows its chapters' own titles.
            translatedTitle: original ? '' : c.translatedTitle,
            sourceHref: c.sourceHref,
            imageRefs: _imageRefs(c.imageRefs),
            sourceUrl: c.sourceUrl,
            number: c.chapterIndex + 1,
          ),
      };
      final sources = <ReaderSourceBatch>[];
      for (final batch in batches) {
        // The book's details (title, author) are not part of its text.
        if (original && batch.row.batchType == 'metadata') continue;
        final junctions = await db.chapterBatchJunctionDao.getJunctionsForBatch(
          batch.row.id,
        );
        sources.add(
          _source(batch, original: original, [
            for (final j in junctions)
              if (chapters[j.chapterId] != null) chapters[j.chapterId]!,
          ]),
        );
      }
      final translatedTitle = original
          ? ''
          : book?.translatedTitle?.trim() ?? '';
      return buildReaderBook(
        title: translatedTitle.isNotEmpty ? translatedTitle : book?.title ?? '',
        batches: sources,
        original: original,
      );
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

ReaderSourceBatch _source(
  ReviewBatch batch,
  List<ReaderSourceChapter> chapters, {
  bool original = false,
}) {
  if (original) {
    return ReaderSourceBatch(
      batchIndex: batch.batchIndex,
      originalPages: splitStoredPages(batch.row.originalText),
      document: originalDocument(batch.batchIndex, batch.row.originalText),
      chapters: chapters,
    );
  }
  return ReaderSourceBatch(
    batchIndex: batch.batchIndex,
    originalPages: splitStoredPages(batch.row.originalText),
    document: batch.document,
    chapters: chapters,
    issues: batch.issues,
    legacyPages: batch.isLegacy
        ? splitStoredPages(batch.row.translatedText)
        : null,
  );
}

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
      // A book stored before pictures were kept gets them on first use.
      Future<void>? kept;
      final loader = ReaderImageLoader(
        sourcePath: ref.watch(epubPathProvider),
        cacheDirectory: _imageCache,
        stored: (path) async {
          await (kept ??= store.ensureStored(bookId));
          return store.find(bookId, path);
        },
        storedWeb: (url) => store.findWeb(bookId, url),
        keepWeb: (url, bytes) => store.keepWebPicture(bookId, url, bytes),
      );
      ref.onDispose(loader.dispose);
      return loader;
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

  /// Called after each saved move through the book, with the place and
  /// whether the book had a place before (false the first time it opens).
  final void Function(ReaderPosition position, {required bool moved})? onSaved;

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

  void save(ReaderPosition position) {
    if (position == state) return;
    final moved = state != null;
    state = position;
    _prefs.setString(keyFor(_bookId), jsonEncode(position.toJson()));
    onSaved?.call(position, moved: moved);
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
        onSaved: (position, {required moved}) {
          // Opening a book for the first time only looks at it; reading
          // starts with the first move from the page it opened on.
          if (moved) ref.read(lastReadProvider.notifier).markRead(bookId);
          // The synced copy, for the account's other devices.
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
