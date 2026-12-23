import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/utils/book_id.dart';
import '../../input/domain/syosetu/chapter_numbers.dart';
import '../../input/domain/syosetu/syosetu_pages.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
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

/// Per book: chapters stored in the app, and how many are translated and
/// read.
final chapterCountsProvider =
    StreamProvider<Map<String, ({int stored, int translated, int read})>>(
      (ref) => ref.watch(databaseProvider).paragraphsDao.watchChapterCounts(),
    );

/// The numbers on its site of the first and the last chapter stored of a
/// web novel; null for a book file, or while there are none.
final webNovelChapterRangeProvider = FutureProvider.autoDispose
    .family<({int first, int last})?, String>((ref, bookId) async {
      final db = ref.watch(databaseProvider);
      ref.watch(bookStructureRevisionProvider);
      ref.watch(
        chapterCountsProvider.select((counts) => counts.value?[bookId]?.stored),
      );
      if (!((await db.booksDao.getBook(bookId))?.isWebNovel ?? false)) {
        return null;
      }
      final held = await HeldChapters.of(db, bookId);
      return held == null ? null : (first: held.first, last: held.last);
    });

/// What to add to a stored chapter's place (from 1) to get its number:
/// a web novel imported from a later chapter starts at that chapter's
/// number on the site. 0 for everything else, or while not known.
final chapterNumberOffsetProvider = Provider.autoDispose.family<int, String>((
  ref,
  bookId,
) {
  final range = ref.watch(webNovelChapterRangeProvider(bookId)).value;
  return range == null ? 0 : range.first - 1;
});

/// The web novel more chapters of [bookId] can be loaded from. Null for a
/// book file, and for a page of a site the user saved and added as one.
final syosetuNovelOfBookProvider = Provider.autoDispose
    .family<SyosetuNovelRef?, String>((ref, bookId) {
      if (!isWebNovelId(bookId)) return null;
      final url = ref.watch(
        bookProvider(bookId).select((book) => book.value?.sourceUrl),
      );
      return novelOfBook(bookId, url);
    });

/// How many chapters a web novel's site lists beyond the ones loaded into
/// the app (0 when none, or for a book file).
final newChaptersOnSiteProvider = Provider.autoDispose.family<int, String>((
  ref,
  bookId,
) {
  final book = ref.watch(bookProvider(bookId)).value;
  final total = book?.totalChapters;
  if (book == null || !book.isWebNovel || total == null) return 0;
  final stored = ref.watch(chapterCountsProvider).value?[bookId]?.stored;
  // A novel imported from a later chapter goes on after its last one.
  final range = ref.watch(webNovelChapterRangeProvider(bookId)).value;
  final loadedUpTo = range?.last ?? stored;
  return loadedUpTo != null && total > loadedUpTo ? total - loadedUpTo : 0;
});
