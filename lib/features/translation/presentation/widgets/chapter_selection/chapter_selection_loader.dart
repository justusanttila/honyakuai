import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../core/providers/translation_providers.dart';
import '../../../../../services/app_logger.dart';
import '../../../../books/domain/book_structure.dart';

/// Reads the file of a book never opened before and keeps what it holds.
/// A stored book is left as it is. Throws when the file can't be read.
Future<void> loadBookChapters({
  required WidgetRef ref,
  required String epubPath,
  required String bookId,
}) async {
  Future<void> load() async {
    final dao = ref.read(translationRepositoryProvider).db.paragraphsDao;
    if (await dao.bookHasChapters(bookId)) return;
    await ref
        .read(bookStructureProvider)
        .storeFromFile(bookId: bookId, path: epubPath);
  }

  try {
    await load();
  } catch (e) {
    if (!_isRecoverableDatabaseError(e)) rethrow;
    AppLogger().i('Database connection issue detected, retrying after delay');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await load();
  }
}

bool _isRecoverableDatabaseError(Object error) {
  final text = error.toString();
  return text.contains('Can\'t re-open a database after closing it') ||
      text.contains('database connection');
}
