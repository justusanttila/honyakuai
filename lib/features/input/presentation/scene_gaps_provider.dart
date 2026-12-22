import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';
import '../../books/domain/book_details_service.dart';
import '../domain/scene_gap_backfill.dart';

/// Puts the scene breaks back into web novel [bookId] when it was imported
/// before they were kept (see [SceneGapBackfill]). Done once per book; the
/// book page starts it and the reader waits for it.
final sceneGapsProvider = FutureProvider.family<void, String>((
  ref,
  bookId,
) async {
  final prefs = ref.read(sharedPreferencesProvider);
  final key = SceneGapBackfill.prefsKey(bookId);
  if (prefs.getBool(key) ?? false) return;
  final db = ref.read(databaseProvider);
  final book = await db.booksDao.getBook(bookId);
  final path = book?.epubPath;
  if (book == null || !book.isWebNovel || path == null) return;
  try {
    final changed = await SceneGapBackfill.run(db, bookId, path);
    if (changed > 0) {
      AppLogger().i('Scene breaks put back in $changed chapters of $bookId');
    }
    await prefs.setBool(key, true);
  } catch (e) {
    AppLogger().w('Could not put the scene breaks back in $bookId: $e');
  }
});
