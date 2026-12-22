import '../../../core/database/app_database.dart';
import '../domain/chapter_text.dart';
import 'chapter_texts.dart';

/// Finds what comes before a place in a book.
extension EarlierText on AppDatabase {
  /// The translated paragraphs right before [place] in the book, in order:
  /// at least [minCharacters] of translation, or all there is. Paragraphs
  /// that are only a picture are left out.
  Future<List<ChapterParagraph>> earlierText(
    String bookId,
    ({int chapterIndex, int number}) place, {
    required int minCharacters,
  }) async {
    final result = <ChapterParagraph>[];
    var characters = 0;
    for (final chapter in await chaptersDao.chaptersUpTo(
      bookId,
      place.chapterIndex,
    )) {
      final text = chapterTextOf(
        chapter,
        await paragraphsDao.rowsOf(chapter.id),
      );
      for (final p in text.paragraphs.reversed) {
        if (chapter.chapterIndex == place.chapterIndex &&
            p.number >= place.number) {
          continue;
        }
        if (!p.isTranslated || p.isPicture) continue;
        result.add(p);
        characters += p.translation!.length;
        if (characters >= minCharacters) return result.reversed.toList();
      }
    }
    return result.reversed.toList();
  }
}
