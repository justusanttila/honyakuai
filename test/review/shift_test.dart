import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/review/domain/translation_shift.dart';

import '../helpers/texts.dart';

void main() {
  List<String?> moved(
    List<Line> lines, {
    required int from,
    int? to,
    required bool down,
  }) => [
    for (final p in shiftTranslations(
      textOf(lines),
      from: from,
      to: to,
      down: down,
    ).text.paragraphs)
      p.translation,
  ];

  group('moving translations', () {
    test('down makes room for a paragraph the model skipped', () {
      expect(
        moved(
          [('一', 'One'), ('二', 'Three'), ('三', 'Four'), ('四', null)],
          from: 2,
          down: true,
        ),
        ['One', null, 'Three', 'Four'],
      );
    });

    test('down keeps the last text when it has nowhere to go', () {
      expect(
        moved(
          [('一', 'Two'), ('二', 'Three'), ('三', 'End')],
          from: 1,
          down: true,
        ),
        [null, 'Two', 'Three\nEnd'],
      );
    });

    test('up joins the halves of a paragraph the model split', () {
      expect(
        moved(
          [('一', 'One,'), ('二', 'and more.'), ('三', 'Two')],
          from: 2,
          down: false,
        ),
        ['One, and more.', 'Two', null],
      );
    });

    test('only as far as asked, and past pictures', () {
      expect(
        moved(
          [
            ('一', 'Two'),
            ('{{IMG:0}}', '{{IMG:0}}'),
            ('二', null),
            ('三', 'Three'),
          ],
          from: 1,
          to: 3,
          down: true,
        ),
        [null, '{{IMG:0}}', 'Two', 'Three'],
      );
    });

    test('there has to be a paragraph to move to', () {
      final lines = [('一', 'One'), ('二', 'Two')];
      expect(() => moved(lines, from: 1, down: false), throwsArgumentError);
      expect(() => moved(lines, from: 2, down: true), throwsArgumentError);
    });
  });

  group('in the book', () {
    late AppDatabase db;
    setUp(() async {
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      await db.seedBook('book');
      await db.seedChapter('book', 0, [
        ('一。', 'One.'),
        ('二。', 'Three.'),
        ('三。', null),
      ]);
    });
    tearDown(() => db.close());

    test('a note goes with its text, and one undo puts it all back, also '
        'after a restart', () async {
      final repo = ReviewRepository(database: db);
      await repo.addIssue(
        'book',
        0,
        const TranslationIssue(
          code: 'review',
          severity: IssueSeverity.warning,
          origin: IssueOrigin.review,
          message: 'Reads oddly',
          alias: 'c1.2',
        ),
      );
      await repo.shift(
        bookId: 'book',
        chapterIndex: 0,
        from: 2,
        down: true,
        glossary: const [],
      );
      expect(await db.translationsOf('book', 0), ['One.', '', 'Three.']);
      Future<String?> noteAt() async => (await repo.chapter(
        'book',
        0,
      )).issues.where((i) => i.code == 'review').single.alias;
      expect(await noteAt(), 'c1.3');

      // A new repository, as after a restart: the history is stored.
      final later = ReviewRepository(database: db);
      final edit = (await later.watchEdits('book').first).single;
      expect(edit.description, 'Moved translations down from c1.2');
      await later.undo('book', edit, const []);
      expect(await db.translationsOf('book', 0), ['One.', 'Three.', '']);
      expect(await noteAt(), 'c1.2');
      expect(await later.watchEdits('book').first, isEmpty);
    });
  });
}
