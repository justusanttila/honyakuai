import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../domain/services/batch_estimates.dart';
import '../../domain/session/translation_context_settings.dart';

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

/// Whether any of the book's metadata is translated: its title, synopsis or
/// tags, or some chapter titles, though the rest may still wait.
final hasTranslatedMetadataProvider = StreamProvider.family<bool, String>((
  ref,
  bookId,
) {
  final db = ref.watch(translationRepositoryProvider).db;
  return db.chaptersDao.watchHasTranslatedMetadata(bookId);
});

/// Bumped when chapters are added to a book that is already loaded (a
/// Syosetu novel loaded in parts), so the chapter list reads them again.
final bookStructureRevisionProvider = StateProvider<int>((ref) => 0);

/// How many tokens of translation each batch of book [bookId] is expected
/// to take ([BatchEstimates]), for the estimate above the Translate button
/// and a running translation's percentage. Measured again when the book's
/// batches are split again or the target language changes.
final batchEstimatesProvider = FutureProvider.family<BatchEstimates, String>((
  ref,
  bookId,
) async {
  ref.watch(bookStructureRevisionProvider);
  final db = ref.watch(translationRepositoryProvider).db;
  final measure = await batchMeasureForBook(
    db,
    bookId,
    settings: ref.read(translationContextSettingsProvider),
    targetLanguage: ref.watch(targetLanguageProvider),
  );
  return BatchEstimates.forBook(db, bookId, measure);
});

/// [batchEstimatesProvider] for some batches only, their numbers joined by
/// commas: a few chosen chapters of a novel of thousands are measured at
/// once instead of after the whole book.
final selectedBatchEstimatesProvider = FutureProvider.autoDispose
    .family<BatchEstimates, ({String bookId, String batches})>((
      ref,
      selection,
    ) async {
      ref.watch(bookStructureRevisionProvider);
      final db = ref.watch(translationRepositoryProvider).db;
      final measure = await batchMeasureForBook(
        db,
        selection.bookId,
        settings: ref.read(translationContextSettingsProvider),
        targetLanguage: ref.watch(targetLanguageProvider),
      );
      return BatchEstimates.forBook(
        db,
        selection.bookId,
        measure,
        only: {
          for (final n in selection.batches.split(','))
            if (n.isNotEmpty) int.parse(n),
        },
      );
    });
