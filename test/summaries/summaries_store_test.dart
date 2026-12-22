import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/paragraphs/data/save_request.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';

import '../helpers/requests.dart';
import '../helpers/texts.dart';

void main() {
  late AppDatabase db;
  late ReviewRepository repo;
  late int chapter;

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = ReviewRepository(database: db);
    final series = await db.projectsDao.createProject('Saga');
    await db.seedBook('book', projectId: series);
    chapter = await db.seedChapter('book', 0, [
      ('一。', 'One.'),
      ('二。', 'Two.'),
      ('三。', 'Three.'),
      ('四。', 'Four.'),
    ]);
  });
  tearDown(() => db.close());

  Future<int> row(int number) async =>
      (await db.chapterText(chapter))!.paragraph(number)!.id;
  Future<List<String>> lines() async => [
    for (final l in await db.summariesDao.linesOf('book'))
      '${l.alias} ${l.text}${l.outdated ? ' ?' : ''}',
  ];

  test('translating again replaces the lines of what was translated', () async {
    await db.summariesDao.setLine(await row(1), 'Old start.');
    await db.summariesDao.setLine(await row(3), 'Old middle.');
    final text = (await db.chapterText(chapter))!;
    await db.saveRequest(
      answered(requestFor([text]), [
        {
          'pages': {'p0': '⟦1⟧ A.\n⟦2⟧ B.\n⟦3⟧ C.\n⟦4⟧ D.'},
          'summaries': {'1': '- 2 Rin wins.'},
        },
      ]),
    );
    expect(await lines(), ['c1.2 Rin wins.']);

    // An answer without a summary leaves the old one.
    await db.saveRequest(
      answered(requestFor([(await db.chapterText(chapter))!]), [
        {
          'pages': {'p0': '⟦1⟧ E.\n⟦2⟧ F.\n⟦3⟧ G.\n⟦4⟧ H.'},
        },
      ]),
    );
    expect(await lines(), ['c1.2 Rin wins.']);
  });

  test('a reset takes the summary along', () async {
    await db.summariesDao.setLine(await row(1), 'Rin wins.');
    await db.paragraphsDao.clearTranslations([chapter]);
    expect(await lines(), isEmpty);
  });

  test('an edit by hand marks the line before it, and undo unmarks', () async {
    await db.summariesDao.setLine(await row(1), 'Rin wins.');
    await db.summariesDao.setLine(await row(4), 'Kaito leaves.');
    final edit = await repo.replaceParagraphs(
      bookId: 'book',
      chapterIndex: 0,
      from: 3,
      to: 3,
      lines: ['Tres.'],
      glossary: const [],
      byHand: true,
    );
    expect(await lines(), ['c1.1 Rin wins. ?', 'c1.4 Kaito leaves.']);
    await repo.undo('book', edit, const []);
    expect(await lines(), ['c1.1 Rin wins.', 'c1.4 Kaito leaves.']);

    // The assistant's own edits don't mark: it corrects the line itself.
    await repo.replaceParagraphs(
      bookId: 'book',
      chapterIndex: 0,
      from: 3,
      to: 3,
      lines: ['Tres.'],
      glossary: const [],
      summaries: {1: 'Kaito wins.'},
    );
    expect(await lines(), ['c1.1 Kaito wins.', 'c1.4 Kaito leaves.']);
  });

  test('a line set by hand can be undone, and emptied it goes', () async {
    await db.summariesDao.setLine(await row(1), 'Rin wins.', outdated: true);
    final edit = await repo.setSummary(
      bookId: 'book',
      chapterIndex: 0,
      number: 1,
      text: 'Rin wins.',
    );
    expect(await lines(), ['c1.1 Rin wins.']);
    await repo.undo('book', edit, const []);
    expect(await lines(), ['c1.1 Rin wins. ?']);
    await repo.setSummary(bookId: 'book', chapterIndex: 0, number: 1, text: '');
    expect(await lines(), isEmpty);
  });

  test("a name changed in the series' glossary changes in the lines", () async {
    final series = (await db.projectsDao.getProjects()).single.id;
    GlossaryEntriesCompanion entry(String english, {int? id}) =>
        GlossaryEntriesCompanion.insert(
          id: Value.absentIfNull(id),
          term: '凛',
          preferredEn: english,
          aliases: [],
          updatedAt: DateTime(2026),
          projectId: Value(series),
        );
    final id = await db.glossaryDao.upsertEntry(entry('Lynn'));
    await db.summariesDao.setLine(await row(1), "Lynn takes Lynna's sword.");
    await db.glossaryDao.upsertEntry(entry('Rin', id: id));
    expect(await lines(), ["c1.1 Rin takes Lynna's sword."]);
  });
}
