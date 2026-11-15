import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/providers/translation_providers.dart';

/// Provider to track which chapters are translated for a specific book
/// Uses .family to accept bookId as a parameter
final translatedChaptersProvider =
    StreamProvider.family<Set<int>, String>((ref, bookId) {
  final repository = ref.watch(translationRepositoryProvider);

  // Watch the database for changes and map to a Set of chapter indices
  return repository.watchTranslatedChapters(bookId).map((chapters) {
    return chapters.map((ch) => ch.chapterIndex).toSet();
  });
});

/// Provider to track which batches are translated for a specific book
/// Uses .family to accept bookId as a parameter
final translatedBatchesProvider =
    StreamProvider.family<Set<int>, String>((ref, bookId) {
  final repository = ref.watch(translationRepositoryProvider);

  // Watch the database for changes and map to a Set of batch indices
  return repository.watchTranslatedBatches(bookId).map((batches) {
    return batches.map((b) => b.batchIndex).toSet();
  });
});

/// Provider to check if any translated content chapters exist for a book (reactive)
/// Filters out metadata batches and only counts content batches
final hasTranslatedChaptersProvider =
    StreamProvider.family<bool, String>((ref, bookId) {
  final repository = ref.watch(translationRepositoryProvider);

  // Watch translated batches and filter for content batches only
  return repository.watchTranslatedBatches(bookId).map((batches) {
    return batches.any((batch) => batch.batchType == 'content' && batch.isTranslated);
  });
});

/// Bumped when chapters are added to a book that is already loaded (a
/// Syosetu novel loaded in parts), so the chapter list reads them again.
final bookStructureRevisionProvider = StateProvider<int>((ref) => 0);
