import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/database/daos/paragraphs_dao.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../data/repositories/translation_repository.dart';
import '../../domain/session/batch_sizing.dart';
import '../../domain/session/translation_context_settings.dart';

/// A book's chapters in order, with how much of each is translated. Reads
/// no text, so it stays cheap for books of a thousand chapters.
final bookChaptersProvider = StreamProvider.family<List<ChapterCounts>, String>(
  (ref, bookId) =>
      ref.watch(databaseProvider).paragraphsDao.watchCounts(bookId),
);

/// The indices of a book's fully translated chapters.
final translatedChaptersProvider = StreamProvider.family<Set<int>, String>(
  (ref, bookId) => ref
      .watch(databaseProvider)
      .paragraphsDao
      .watchTranslatedChapterIndices(bookId),
);

/// Whether any of the book's text is translated (its titles do not count).
final hasTranslatedChaptersProvider = StreamProvider.family<bool, String>(
  (ref, bookId) =>
      ref.watch(databaseProvider).paragraphsDao.watchHasTranslation(bookId),
);

/// Whether any of the book's metadata is translated: its title, synopsis or
/// tags, or some chapter titles, though the rest may still wait.
final hasTranslatedMetadataProvider = StreamProvider.family<bool, String>(
  (ref, bookId) => ref
      .watch(databaseProvider)
      .chaptersDao
      .watchHasTranslatedMetadata(bookId),
);

final _bookRowProvider = StreamProvider.family(
  (ref, String bookId) =>
      ref.watch(databaseProvider).booksDao.watchBook(bookId),
);

/// Whether the book's title, synopsis, tags and all its chapter titles are
/// translated.
final bookDetailsTranslatedProvider = Provider.family<bool, String>((
  ref,
  bookId,
) {
  final book = ref.watch(_bookRowProvider(bookId)).value;
  final chapters = ref.watch(bookChaptersProvider(bookId)).value;
  return book != null &&
      chapters != null &&
      TranslationRepository.bookDetailsDone(book, [
        for (final c in chapters)
          (title: c.title, translated: c.translatedTitle),
      ]);
});

/// Bumped when chapters are added to a book that is already loaded (a
/// Syosetu novel loaded in parts), or its text left the device, so what
/// was read from it is read again.
final bookStructureRevisionProvider = StateProvider<int>((ref) => 0);

/// How long book [bookId]'s translation is expected to be, for the estimate
/// above the Translate button.
final batchMeasureProvider = FutureProvider.family<BatchMeasure, String>(
  (ref, bookId) => batchMeasureForBook(
    ref.watch(databaseProvider),
    bookId,
    settings: ref.watch(translationContextSettingsProvider),
    targetLanguage: ref.watch(targetLanguageProvider),
  ),
);
