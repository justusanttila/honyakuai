import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers/translation_providers.dart';

/// The indices of a book's fully translated chapters. Reads only the
/// indices, so it stays cheap for books of a thousand chapters.
final translatedChaptersProvider = StreamProvider.family<Set<int>, String>((
  ref,
  bookId,
) {
  final db = ref.watch(translationRepositoryProvider).db;
  return db.chapterBatchJunctionDao.watchTranslatedChapterIndices(bookId);
});

/// The indices of a book's translated batches, without their text.
final translatedBatchesProvider = StreamProvider.family<Set<int>, String>((
  ref,
  bookId,
) {
  final db = ref.watch(translationRepositoryProvider).db;
  return db.chapterBatchJunctionDao.watchTranslatedBatchIndices(bookId);
});

/// Whether any content batch of the book is translated (metadata does not
/// count).
final hasTranslatedChaptersProvider = StreamProvider.family<bool, String>((
  ref,
  bookId,
) {
  final db = ref.watch(translationRepositoryProvider).db;
  return db.chapterBatchJunctionDao.watchHasTranslatedContent(bookId);
});

/// Bumped when chapters are added to a book that is already loaded (a
/// Syosetu novel loaded in parts), so the chapter list reads them again.
final bookStructureRevisionProvider = StateProvider<int>((ref) => 0);
