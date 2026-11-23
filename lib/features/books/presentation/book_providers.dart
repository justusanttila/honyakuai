import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../input/domain/syosetu/syosetu_importer.dart';
import '../../input/domain/syosetu/syosetu_pages.dart';
import '../../projects/domain/project_library.dart';
import '../domain/book_details_service.dart';

final bookDetailsServiceProvider = Provider<BookDetailsService>(
  (ref) => BookDetailsService(ref.watch(databaseProvider)),
);

/// One stored book, kept up to date.
final bookProvider = StreamProvider.autoDispose.family<Book?, String>(
  (ref, bookId) => ref.watch(databaseProvider).booksDao.watchBook(bookId),
);

/// Every book, the one opened last first.
final allBooksProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(databaseProvider).booksDao.watchAllBooks(),
);

/// Per book: chapters stored in the app and how many are translated.
final chapterCountsProvider =
    StreamProvider<Map<String, ({int stored, int translated})>>(
      (ref) => ref
          .watch(databaseProvider)
          .chapterBatchJunctionDao
          .watchChapterCounts(),
    );

/// Whether a book's file is where the app last saw it.
final bookFileExistsProvider = FutureProvider.autoDispose.family<bool, String?>(
  (ref, path) => ProjectLibrary.fileExists(path),
);

/// The chapter numbers a web novel's file holds, keyed by the file and how
/// many chapters are stored, so loading more reads it again.
final webNovelChapterRangeProvider = FutureProvider.autoDispose
    .family<({int first, int last})?, (String?, int?)>(
      (ref, key) => webNovelChapterRange(key.$1),
    );

/// What to add to a stored chapter's place (from 1) to get its number:
/// a web novel imported from a later chapter starts at that chapter's
/// number on the site. 0 for everything else, or while not known.
final chapterNumberOffsetProvider = Provider.autoDispose.family<int, String>((
  ref,
  bookId,
) {
  final book = ref.watch(bookProvider(bookId)).valueOrNull;
  if (book == null || !book.isWebNovel) return 0;
  final stored = ref.watch(chapterCountsProvider).valueOrNull?[bookId]?.stored;
  final range = ref
      .watch(webNovelChapterRangeProvider((book.epubPath, stored)))
      .valueOrNull;
  return range == null ? 0 : range.first - 1;
});

/// The web novel a book was imported from, or `null`.
final syosetuNovelOfBookProvider = FutureProvider.autoDispose
    .family<SyosetuNovelRef?, String?>((ref, path) => syosetuNovelOfFile(path));

/// How many chapters a web novel's site lists beyond the ones loaded into
/// the app (0 when none, or for a book file).
final newChaptersOnSiteProvider = Provider.autoDispose.family<int, String>((
  ref,
  bookId,
) {
  final book = ref.watch(bookProvider(bookId)).valueOrNull;
  final total = book?.totalChapters;
  if (book == null || !book.isWebNovel || total == null) return 0;
  final stored = ref.watch(chapterCountsProvider).valueOrNull?[bookId]?.stored;
  // A novel imported from a later chapter goes on after its last one.
  final range = ref
      .watch(webNovelChapterRangeProvider((book.epubPath, stored)))
      .valueOrNull;
  final loadedUpTo = range?.last ?? stored;
  return loadedUpTo != null && total > loadedUpTo ? total - loadedUpTo : 0;
});
