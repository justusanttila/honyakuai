import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../services/app_logger.dart';
import '../../glossary/data/repositories/glossary_repository.dart';
import '../../paragraphs/data/batch_upgrade.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../domain/review_repository.dart';
import '../domain/translation_checks.dart';
import 'review_providers.dart';

/// Checks books again, once each, when their warnings came from older rules:
/// those translated before the text became paragraphs, and every book when
/// [TranslationChecks.rulesVersion] was raised. What the user
/// chose to ignore stays ignored.
///
/// Watched while the app runs, so the lists in Review are right without
/// anyone asking. A book whose translation is running waits for the next
/// start.
final upgradeRecheckProvider = FutureProvider<void>((ref) async {
  // Again when a book from before came down from the cloud.
  ref.watch(bookStructureRevisionProvider);
  final db = ref.watch(databaseProvider);
  final repository = ref.watch(reviewRepositoryProvider);
  var closed = false;
  ref.onDispose(() => closed = true);
  try {
    await recheckUpgradedBooks(db, repository, stopped: () => closed);
  } on Object catch (error) {
    // The library closed underneath it, say: the next start goes on.
    AppLogger().w('Could not check the older translations again: $error');
  }
});

/// Checks the books last checked by older rules, chapter by chapter, until
/// [stopped].
Future<void> recheckUpgradedBooks(
  AppDatabase db,
  ReviewRepository repository, {
  bool Function()? stopped,
}) async {
  bool stop() => stopped?.call() ?? false;
  await noteOutdatedChecks(db, TranslationChecks.rulesVersion);
  for (final bookId in await booksToRecheck(db)) {
    if (stop()) return;
    final book = await db.booksDao.getBook(bookId);
    if (book != null) {
      final glossary = await GlossaryRepository(
        database: db,
      ).fetchGlossary(projectId: book.projectId);
      try {
        for (final chapter in await repository.chapters(bookId)) {
          if (stop()) return;
          if (chapter.translatedCount == 0) continue;
          await repository.recheck(bookId, chapter.chapterIndex, glossary);
          // Lets the screen draw between chapters.
          await Future<void>.delayed(Duration.zero);
        }
      } on ChapterBusyException {
        continue;
      }
    }
    await recheckDone(db, bookId);
  }
}
