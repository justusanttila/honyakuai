import '../../../core/database/app_database.dart';
import '../../translation/domain/services/translation_engine.dart';
import 'chapter_texts.dart';

/// Stores what a translation request brought.
extension SaveRequest on AppDatabase {
  /// Saves the paragraphs [output] translated with their notes, and the
  /// pictures the request covers as they are. A paragraph it has no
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
    await paragraphsDao.saveTranslations(translations);
    await paragraphsDao.saveJoined(joined);
    await saveIssues([
      ...output.translated,
      for (final p in output.untranslated)
        if (!p.isTranslated) p,
    ], output.issues);
  });
}
