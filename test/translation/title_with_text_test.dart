import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/paragraphs/data/save_request.dart';
import 'package:honyakuai/features/translation/domain/request/translation_request.dart';

import '../helpers/requests.dart';
import '../helpers/texts.dart';

void main() {
  late AppDatabase db;
  late int id;

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    await db.seedBook('book');
    id = await db.seedChapter('book', 4, [('雨が降った。', null)], title: '第五話 竜の谷');
  });
  tearDown(() => db.close());

  Future<TranslationRequest> request() async {
    final chapter = (await db.chapterText(id))!;
    return TranslationRequest([
      RequestPart(chapter: chapter, paragraphs: chapter.paragraphs),
    ]);
  }

  Map<String, dynamic> answer(String title) => {
    'pages': {'p0': '⟦1⟧ It rained.'},
    'glossary_entries': <Object>[],
    'titles': {'5': title},
  };

  Future<String> title() async =>
      (await db.chaptersDao.getChapter(id))!.translatedTitle;

  test('the title comes with the text and is stored with it', () async {
    final asked = await request();
    expect(asked.titleQuestion, contains('"5": 第五話 竜の谷'));
    await db.saveRequest(
      answered(asked, [answer(' Chapter 5:  The Dragon Valley ')]),
    );
    expect(await title(), 'Chapter 5: The Dragon Valley');
    expect(await db.translationsOf('book', 4), ['It rained.']);
    // It has one now.
    expect((await request()).untitledChapters, isEmpty);
  });

  test('a title left in Japanese is not taken', () async {
    await db.saveRequest(answered(await request(), [answer('第五話 竜の谷')]));
    expect(await title(), isEmpty);
    expect(await db.translationsOf('book', 4), ['It rained.']);
  });

  test('a title typed meanwhile stays', () async {
    final asked = await request();
    await db.chaptersDao.updateTranslatedTitle(id, 'Mine');
    await db.saveRequest(answered(asked, [answer('The Dragon Valley')]));
    expect(await title(), 'Mine');
  });

  test('a bare number is no title to translate', () async {
    await db.customStatement("UPDATE chapters SET title = '5'");
    expect((await request()).titleQuestion, isNull);
  });
}
