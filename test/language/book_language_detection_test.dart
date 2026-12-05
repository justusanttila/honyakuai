import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/language/book_language_detection.dart';
import 'package:honyakuai/core/language/book_languages.dart';
import 'package:honyakuai/core/language/languages.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  Future<void> addBook(String id, String language, String text) async {
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: id,
            title: id,
            language: language,
            createdAt: DateTime(2026),
            lastAccessedAt: DateTime(2026),
          ),
        );
    await db.batchesDao.insertBatch(
      BatchesCompanion.insert(
        bookId: id,
        batchIndex: 1,
        batchType: 'content',
        originalText: text,
        translatedText: '',
      ),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  });
  tearDown(() => db.close());

  const korean =
      '<p>김독자는 지하철에서 눈을 떴다. 스마트폰 화면에는 낯선 메시지가 떠 '
      '있었다.</p><p>그는 이 소설의 결말을 알고 있는 유일한 독자였다. 유중혁은 '
      '아직 이 사실을 모르고 있었다.</p>';

  test('a new book gets the language of its text', () async {
    await addBook('k', Languages.unknown, korean);
    expect(await BookLanguageDetection.ensure(db, prefs, 'k'), 'ko');
    expect((await db.booksDao.getBook('k'))!.language, 'ko');
    final pair = await languagesOfBook(db, 'k', 'en');
    expect(pair.source.name, 'Korean');
    expect(pair.target.name, 'English');
  });

  test('an older book stored as Japanese is corrected once', () async {
    await addBook('old', 'ja', korean);
    expect(await BookLanguageDetection.ensure(db, prefs, 'old'), 'ko');
    // A choice by hand afterwards stays.
    await BookLanguageDetection.choose(db, prefs, 'old', 'ja');
    expect(await BookLanguageDetection.ensure(db, prefs, 'old'), 'ja');
  });

  test('unclear text leaves the language unknown, read as Japanese', () async {
    await addBook('x', Languages.unknown, '<p>1234 — !!</p>');
    expect(
      await BookLanguageDetection.ensure(db, prefs, 'x'),
      Languages.unknown,
    );
    final pair = await languagesOfBook(db, 'x', 'en');
    expect(pair.isJapaneseToEnglish, isTrue);
  });

  test('Japanese stays Japanese, furigana left out', () async {
    await addBook(
      'j',
      'ja',
      '<p>俺は<ruby>東城<rt>とうじょう</rt></ruby>刃更。どこにでもいる普通の高校生'
      'だったはずなのに、ある日突然、異世界に召喚されてしまった。</p>',
    );
    expect(await BookLanguageDetection.ensure(db, prefs, 'j'), 'ja');
  });
}
