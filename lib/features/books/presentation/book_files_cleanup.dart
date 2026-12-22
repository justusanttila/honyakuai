import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/database_provider.dart';
import '../../../services/app_logger.dart';
import '../../projects/presentation/project_controller.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../domain/book_structure.dart';

/// Leaves one original of every book: the one in the library. Books added
/// by an older version still name the file they came from; what only that
/// file has is stored, and the app's copies no book needs are deleted.
/// Runs in the background as the app starts and when another account's
/// library opens, and has nothing to do once every book is stored. A book
/// whose file can't be read keeps it for the next start.
final bookFilesCleanupProvider = FutureProvider<void>((ref) async {
  final db = ref.watch(databaseProvider);
  final structure = ref.watch(bookStructureProvider);
  try {
    // The library may be opening: which book is open is settled first.
    await ref.watch(projectInitializerProvider.future);
    var stored = 0;
    for (final book in await db.booksDao.getAllBooks()) {
      if (book.epubPath == null || book.downloadState != null) continue;
      if (!ref.mounted) return;
      try {
        await structure.takeFromFile(book.id);
        stored++;
      } on Object catch (e) {
        AppLogger().w('${book.id} still needs its file: $e');
      }
    }
    if (!ref.mounted) return;
    if (stored > 0) {
      AppLogger().i('$stored books no longer need their files');
      ref.read(bookStructureRevisionProvider.notifier).state++;
    }
    await structure.ownFiles.removeUnused(db);
  } on Object catch (e) {
    // A library that closed meanwhile goes on when it opens again.
    AppLogger().w('Could not finish storing the book files: $e');
  }
});
