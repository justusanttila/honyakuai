import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/paragraphs/data/batch_upgrade.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/review/presentation/upgrade_recheck.dart';

import '../helpers/texts.dart';

const _outdated = TranslationIssue(
  code: 'glossary',
  severity: IssueSeverity.warning,
  origin: IssueOrigin.check,
  message: 'An older rule found a name here.',
  alias: 'c1.1',
);

void main() {
  late AppDatabase db;
  late ReviewRepository repo;
  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = ReviewRepository(database: db);
    await db.seedBook('book');
    await db.seedChapter('book', 0, [
      ('朝が来た。', 'Morning came.'),
      ('夜が来た。', '夜が来た。'),
    ]);
    await repo.addIssue('book', 0, _outdated);
    await noteForRecheck(db, 'book');
  });
  tearDown(() => db.close());

  test('a book from before is checked again by today\'s rules, once', () async {
    await recheckUpgradedBooks(db, repo);
    final issues = (await repo.chapter('book', 0)).issues;
    expect(issues.map((i) => i.alias), everyElement('c1.2'));
    expect(issues.map((i) => i.code), contains('leftover_japanese'));
    expect(await booksToRecheck(db), isEmpty);
  });

  test('a book being translated waits for the next start', () async {
    await recheckUpgradedBooks(
      db,
      ReviewRepository(database: db, isChapterBusy: (_, _) => true),
    );
    expect(await booksToRecheck(db), ['book']);
  });

  test('newer rules have every translated book checked again, once', () async {
    await recheckUpgradedBooks(db, repo);
    await repo.addIssue('book', 0, _outdated);
    await db.seedBook('untranslated');
    await db.seedChapter('untranslated', 0, [('朝が来た。', null)]);

    await recheckUpgradedBooks(db, repo);
    expect(
      (await repo.chapter('book', 0)).issues.map((i) => i.alias),
      contains('c1.1'),
      reason: 'the rules are the same as last time',
    );

    await noteOutdatedChecks(db, TranslationChecks.rulesVersion + 1);
    expect(await booksToRecheck(db), ['book']);
    await recheckUpgradedBooks(db, repo);
    expect(
      (await repo.chapter('book', 0)).issues.map((i) => i.alias),
      everyElement('c1.2'),
    );
  });
}
