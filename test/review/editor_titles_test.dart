import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/texts.dart';

void main() {
  late AppDatabase db;
  late EditorWorkspace ws;
  var titlesChanged = 0;

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    await db.seedBook('book', title: '転生した件');
    await db.seedChapter(
      'book',
      0,
      [('一。', 'One.')],
      title: '第一話　始まり',
      translatedTitle: 'Episode 1: Beginnings',
    );
    titlesChanged = 0;
    ws = EditorWorkspace(
      bookId: 'book',
      repository: ReviewRepository(database: db),
      loadGlossary: () async => [
        GlossaryEntry(
          term: '魔王',
          preferredEnglish: 'Demon Lord',
          notes: 'Title',
        ),
        GlossaryEntry(term: '勇者', preferredEnglish: 'Hero', aliases: ['ゆうしゃ']),
      ],
      saveGlossary: (_) async {},
      retranslate: (_, _, _, {onlyMissing = false}) async => '',
      onEdit: (_) {},
      onTitlesChanged: () => titlesChanged++,
    );
  });
  tearDown(() => db.close());

  Future<String> run(String name, Map<String, dynamic> args) async {
    final tool = buildEditorTools(
      ws,
      EditorMode.edit,
    ).firstWhere((t) => t.definition.name == name);
    final result = await tool.handler(
      mpa.ToolCall(id: 'c', name: name, arguments: args),
    );
    return result.content;
  }

  test('list_chapters shows original and English titles', () async {
    final text = await run('list_chapters', {});
    expect(text, contains('Book title: 「転生した件」 → (no English title yet)'));
    expect(text, contains('Chapter 1: 「第一話　始まり」 → "Episode 1: Beginnings"'));
  });

  test('list_chapters says what the story is about, translated where it '
      'is', () async {
    await db.booksDao.saveDetails('book', synopsis: '勇者が魔王になる。', tags: ['転生']);
    await db.booksDao.saveTranslatedDetails('book', tags: ['Reincarnation']);
    final text = await run('list_chapters', {});
    expect(text, contains('Synopsis: 勇者が魔王になる。'));
    expect(text, contains('Tags: Reincarnation'));
  });

  test('read_chapter starts with its titles', () async {
    final text = await run('read_chapter', {'chapter': 1, 'from': 1, 'to': 99});
    expect(text, startsWith('Chapter 1: 「第一話　始まり」'));
  });

  test(
    'edit_title waits for approval and changes chapter and book titles',
    () async {
      expect(editorMutatingTools, contains('edit_title'));
      final preview = await previewCall(
        ws,
        mpa.ToolCall(
          id: 'p',
          name: 'edit_title',
          arguments: {'chapter': 1, 'title': 'Episode 1: The Beginning'},
        ),
      );
      expect(preview.error, isNull);
      expect(preview.rows.single.source, '第一話　始まり');
      expect(preview.rows.single.before, 'Episode 1: Beginnings');

      await run('edit_title', {
        'chapter': 1,
        'title': 'Episode 1: The Beginning',
      });
      expect(
        (await db.chaptersDao.getChapterByBookAndIndex(
          'book',
          0,
        ))!.translatedTitle,
        'Episode 1: The Beginning',
      );
      await run('edit_title', {'title': 'I Got Reincarnated'});
      expect(
        (await db.booksDao.getBook('book'))!.translatedTitle,
        'I Got Reincarnated',
      );
      expect(titlesChanged, 2);

      final missing = await previewCall(
        ws,
        mpa.ToolCall(
          id: 'q',
          name: 'edit_title',
          arguments: {'chapter': 9, 'title': 'x'},
        ),
      );
      expect(missing.error, 'There is no chapter 9.');
    },
  );

  test('list_glossary lists and filters terms', () async {
    final all = await run('list_glossary', {});
    expect(all, contains('魔王 → Demon Lord · Title'));
    expect(all, contains('勇者 → Hero · aliases: ゆうしゃ'));
    final some = await run('list_glossary', {'query': 'hero'});
    expect(some, isNot(contains('魔王')));
    expect(
      await run('list_glossary', {'query': 'zzz'}),
      'No glossary terms match "zzz".',
    );
  });
}
