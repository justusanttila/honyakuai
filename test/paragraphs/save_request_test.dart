import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/paragraphs/data/save_request.dart';
import 'package:honyakuai/features/paragraphs/domain/chapter_text.dart';

import '../helpers/requests.dart';
import '../helpers/texts.dart';

void main() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    await db.seedBook('book');
  });
  tearDown(() => db.close());

  Future<ChapterText> stored() async => (await db.chapterTexts('book')).single;

  test('saves the paragraphs that came back, and gives pictures their '
      'place', () async {
    await db.seedChapter('book', 0, [
      ('朝が来た。', null),
      ('{{IMG:0}}', null),
      ('夜が来た。', null),
    ]);
    await db.saveRequest(
      answered(requestFor([await stored()]), [
        {
          'pages': {'p0': '⟦1⟧ Morning came.'},
        },
      ]),
    );
    final text = await stored();
    expect(
      [for (final p in text.paragraphs) p.translation],
      ['Morning came.', '{{IMG:0}}', null],
    );
    // The one still open says so in Review.
    final issues = await db.issuesOf(text);
    expect({for (final issue in issues) issue.alias}, {'c1.3'});
  });

  test('lines the model joined become one paragraph; the ones after keep '
      'their numbers', () async {
    await db.seedChapter('book', 0, [
      ('隣の皆女の', null),
      ('子とは友人みたいだ。', null),
      ('「またね！」', null),
    ]);
    await db.saveRequest(
      answered(requestFor([await stored()]), [
        {
          'pages': {'p0': '⟦1+2⟧ She is friends with her.\n⟦3⟧ "See you!"'},
        },
      ]),
    );
    final text = await stored();
    expect([for (final p in text.paragraphs) p.alias], ['c1.1', 'c1.3']);
    expect(text.paragraphs.first.source, '隣の皆女の子とは友人みたいだ。');
    expect(text.isTranslated, isTrue);
  });

  test(
    'a translated paragraph that fails when done again keeps its text',
    () async {
      await db.seedChapter('book', 0, [
        ('朝が来た。', 'Old morning.'),
        ('夜。', 'Old.'),
      ]);
      await db.saveRequest(
        answered(requestFor([await stored()]), [
          {
            'pages': {'p0': '⟦1⟧ Morning came.'},
          },
        ]),
      );
      expect(
        [for (final p in (await stored()).paragraphs) p.translation],
        ['Morning came.', 'Old.'],
      );
    },
  );
}
