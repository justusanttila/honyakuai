import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:read_aloud/read_aloud.dart';

import '../../core/language/languages.dart';
import '../../core/providers/ai_service_provider.dart';
import '../../core/providers/database_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../services/app_logger.dart';
import '../../services/background_work.dart';
import '../reader/presentation/reader_providers.dart';
import '../translation/presentation/providers/translation_state_provider.dart';
import 'domain/listening_text.dart';
import 'domain/word_learning.dart';
import 'listening_beta.dart';
import 'listening_providers.dart';

/// Asks the AI how the new names in a translation are said, right after the
/// run that made it, for those who chose that. Then listening starts without
/// a wait.
final readingsAfterRunProvider = Provider<void>((ref) {
  if (!listeningInBuild) return;
  ref.listen(lastTranslationRunStatsProvider, (_, stats) {
    if (stats != null) unawaited(_learnFrom(ref, stats));
  });
});

Future<void> _learnFrom(Ref ref, TranslationRunStats stats) async {
  final bookId = stats.bookId;
  final settings = ref.read(listeningSettingsProvider);
  // Not after Stop, nor when the provider can't be reached.
  if (bookId == null ||
      stats.wasStopped ||
      stats.translatedChapters.isEmpty ||
      settings.asksAi != true ||
      settings.service != null ||
      Languages.baseOf(ref.read(targetLanguageProvider)) != Languages.english) {
    return;
  }
  final ai = ref.read(aiServiceProvider);
  if (ai == null) return;

  final db = ref.read(databaseProvider);
  final work = Object();
  WordLearning? names;
  BackgroundWork.instance.hold(work, 'Learning how names are said');
  try {
    // Without the voices on the device nobody listens here.
    if (!(await ref.read(voiceFilesProvider.notifier).look()).isReady) return;
    final readings = WordReadings();
    names = await WordLearning.ofBook(db, bookId, readings);
    if (names == null) return;
    final find = await ref.read(unknownWordFinderProvider)(readings);
    final words = <String, UnknownWord>{};
    for (final chapter in await db.chaptersDao.getChaptersByBook(bookId)) {
      if (!stats.translatedChapters.contains(chapter.chapterIndex)) continue;
      final reading = ref.listen(
        readerChapterProvider((bookId: bookId, chapterId: chapter.id)).future,
        (_, _) {},
      );
      try {
        final text = ListeningText.of(await reading.read()).text;
        for (final word in names.missing(await find(text))) {
          words.putIfAbsent(WordReadings.keyOf(word.text), () => word);
        }
      } finally {
        reading.close();
      }
    }
    await names.learn(words.values.toList(), readingModelFor(ai));
  } catch (e) {
    // It is asked for again when the chapter is listened to.
    AppLogger().w('Could not learn how names are said', error: e);
  } finally {
    names?.dispose();
    BackgroundWork.instance.release(work);
  }
}
