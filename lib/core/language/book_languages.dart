import '../database/app_database.dart';
import 'language_profile.dart';
import 'languages.dart';

/// The languages [bookId] is translated between: the book's own language
/// (detected when it was added, or chosen by hand) and the app's
/// translation language [targetLanguage]. A book not found, or one whose
/// language is still unknown, counts as Japanese, as every book did before
/// the app knew other languages.
Future<LanguagePair> languagesOfBook(
  AppDatabase db,
  String bookId,
  String targetLanguage,
) async {
  final book = await db.booksDao.getBook(bookId);
  return languagesOf(book, targetLanguage);
}

/// [languagesOfBook] for a [book] already read.
LanguagePair languagesOf(Book? book, String targetLanguage) {
  final code = book?.language;
  return LanguagePair.of(
    Languages.isKnown(code) ? code : Languages.japanese,
    targetLanguage,
  );
}
