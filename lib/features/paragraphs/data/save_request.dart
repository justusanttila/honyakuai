import '../../../core/database/app_database.dart';
import '../../translation/domain/services/translation_engine.dart';
import 'chapter_texts.dart';

/// Stores what a translation request brought.
extension SaveRequest on AppDatabase {
  /// Saves the paragraphs [output] translated with their notes, and the
  /// pictures the request covers as they are. A title it was asked for goes
  /// to its chapter unless that got one meanwhile. A better title the model has
  /// for a chapter is kept as a suggestion, and what it says happens
  /// replaces the summary lines of the paragraphs asked for. A paragraph it has no
  /// translation for keeps the one from before, if there was one.
  Future<void> saveRequest(RequestOutput output) => transaction(() async {
    final joinedBefore = {
      for (final part in output.request.parts)
        for (final p in part.chapter.paragraphs)
          for (final row in p.rows) row.id: row.id != p.id,
    };
    final translations = <int, String>{
      for (final part in output.request.parts)
        for (final p in part.pictures)
          if (!p.isTranslated) p.id: p.annotatedSource,
    };
    final joined = <int, bool>{};
    for (final p in output.translated) {
      for (final row in p.rows) {
        final isJoined = row.id != p.id;
        translations[row.id] = isJoined ? '' : p.translation!;
        if (joinedBefore[row.id] != isJoined) joined[row.id] = isJoined;
      }
    }
    for (final MapEntry(key: id, value: title) in output.titles.entries) {
      final chapter = await chaptersDao.getChapter(id);
      if (chapter == null || chapter.translatedTitle.trim().isNotEmpty) {
        continue;
      }
      await chaptersDao.updateTranslatedTitle(id, title);
    }
    if (output.isComplete) {
      for (final chapter in output.request.finishedChapters) {
        final better = output.betterTitles[chapter.chapterId];
        final now = await chaptersDao.getChapter(chapter.chapterId);
        if (now == null) continue;
        if (better != null && !now.titleByHand) {
          await chaptersDao.updateTranslatedTitle(now.id, better);
          continue;
        }
        // The user's own title stays, with the better one to look at. One
        // suggested for the translation before goes away.
        if (better == null && now.suggestedTitle == null) continue;
        await chaptersDao.suggestTitle(now.id, better);
      }
    }
    for (final part in output.request.parts) {
      final lines = output.summaries[part.chapter.chapterId];
      if (lines == null) continue;
      await summariesDao.replace([
        for (final p in [...part.paragraphs, ...part.pictures])
          for (final row in p.rows) row.id,
      ], lines);
    }
    await paragraphsDao.saveTranslations(translations);
    await paragraphsDao.saveJoined(joined);
    await saveIssues([
      ...output.translated,
      for (final p in output.untranslated)
        if (!p.isTranslated) p,
    ], output.issues);
  });
}
