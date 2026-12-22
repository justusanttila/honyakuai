import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/database/daos/paragraphs_dao.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../books/domain/book_details_service.dart';
import '../../data/repositories/translation_repository.dart';
import '../../domain/services/translation_orchestrator.dart'
    show BookDetailsPart;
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

final _bookRowProvider = StreamProvider.family(
  (ref, String bookId) =>
      ref.watch(databaseProvider).booksDao.watchBook(bookId),
);

/// How far a book's title, synopsis and chapter titles are translated, for
/// the Details and titles sheet and the button that opens it.
class BookDetailsProgress {
  const BookDetailsProgress({
    required this.missing,
    required this.started,
    this.titles = 0,
    this.translatedTitles = 0,
  });

  /// The parts with something left to translate.
  final Set<BookDetailsPart> missing;

  /// The parts with some translation, which can be reset.
  final Set<BookDetailsPart> started;

  /// Chapter titles worth translating, and those with a translation.
  final int titles;
  final int translatedTitles;
}

/// Null until the book and its chapters are read.
final bookDetailsProgressProvider =
    Provider.family<BookDetailsProgress?, String>((ref, bookId) {
      final book = ref.watch(_bookRowProvider(bookId)).value;
      final chapters = ref.watch(bookChaptersProvider(bookId)).value;
      if (book == null || chapters == null) return null;
      final titles = [
        for (final c in chapters)
          if (TranslationRepository.isTitleToTranslate(c.title)) c,
      ];
      final translated = titles
          .where((c) => c.translatedTitle.trim().isNotEmpty)
          .length;
      bool has(String? text) => (text ?? '').trim().isNotEmpty;
      return BookDetailsProgress(
        missing: {
          if (!has(book.translatedTitle)) BookDetailsPart.title,
          if (book.detailsNeedTranslation) BookDetailsPart.about,
          if (translated < titles.length) BookDetailsPart.chapterTitles,
        },
        started: {
          if (has(book.translatedTitle)) BookDetailsPart.title,
          if (has(book.translatedSynopsis) || book.translatedTagList.isNotEmpty)
            BookDetailsPart.about,
          if (translated > 0) BookDetailsPart.chapterTitles,
        },
        titles: titles.length,
        translatedTitles: translated,
      );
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
