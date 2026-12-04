import 'package:shared_preferences/shared_preferences.dart';

import '../../services/app_logger.dart';
import '../database/app_database.dart';
import 'language_detector.dart';
import 'languages.dart';

/// Works out the language of a stored book from its first batches and
/// saves it on the book.
///
/// Runs once per book: when the book is added, or for a book added before
/// the app knew languages, the first time it is opened. A language chosen
/// by hand ([choose]) is never replaced. When the text does not make the
/// language clear, the book's language stays [Languages.unknown] (or, for
/// an older book, the Japanese it was stored with), and the app asks.
abstract final class BookLanguageDetection {
  static String prefsKey(String bookId) => 'book_language_checked_$bookId';

  /// Characters of text looked at.
  static const sampleChars = 20000;

  /// Detects and saves [bookId]'s language unless that was done before.
  /// Returns the book's language afterwards.
  static Future<String?> ensure(
    AppDatabase db,
    SharedPreferences prefs,
    String bookId,
  ) async {
    final book = await db.booksDao.getBook(bookId);
    if (book == null) return null;
    final key = prefsKey(bookId);
    if (prefs.getBool(key) ?? false) return book.language;
    final texts = await db.batchesDao.firstOriginalTexts(bookId);
    if (texts.isEmpty) return book.language; // Not stored yet; try later.
    final detected = LanguageDetector.detect(sampleOf(texts));
    var language = book.language;
    if (detected.sure && detected.code != book.language) {
      // Chinese saved as just zh keeps a variant chosen before.
      final keepVariant =
          Languages.baseOf(detected.code) == Languages.baseOf(book.language) &&
          detected.code == 'zh';
      if (!keepVariant) {
        language = detected.code;
        await db.booksDao.setLanguage(bookId, language);
        AppLogger().i('Book $bookId is in ${Languages.nameOf(language)}.');
      }
    } else if (!detected.sure) {
      AppLogger().i(
        'Could not tell the language of $bookId for sure (best guess '
        '${detected.code}); it stays ${book.language}.',
      );
    }
    await prefs.setBool(key, true);
    return language;
  }

  /// The language the user chose for [bookId].
  static Future<void> choose(
    AppDatabase db,
    SharedPreferences prefs,
    String bookId,
    String language,
  ) async {
    await db.booksDao.setLanguage(bookId, Languages.normalize(language));
    await prefs.setBool(prefsKey(bookId), true);
  }

  /// The best guess for [bookId] without saving it, for the picker.
  static Future<DetectedLanguage?> guess(AppDatabase db, String bookId) async {
    final texts = await db.batchesDao.firstOriginalTexts(bookId);
    if (texts.isEmpty) return null;
    return LanguageDetector.detect(sampleOf(texts));
  }

  /// Plain text from stored batch HTML: no tags, furigana or entities.
  static String sampleOf(List<String> htmlTexts) {
    final out = StringBuffer();
    for (final html in htmlTexts) {
      out.write(
        html
            .replaceAll(
              RegExp(r'<(rt|rp)\b[^>]*>.*?</\1>', dotAll: true),
              '',
            )
            .replaceAll(RegExp(r'<[^>]*>'), ' ')
            .replaceAll(RegExp(r'&#?\w+;'), ' ')
            .replaceAll(RegExp(r'\{\{IMG:\d+\}\}'), ' '),
      );
      out.write('\n');
      if (out.length > sampleChars) break;
    }
    final text = out.toString();
    return text.length > sampleChars ? text.substring(0, sampleChars) : text;
  }
}
