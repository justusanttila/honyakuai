import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/books/data/own_book_files.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/input/domain/book_input_parser.dart';
import 'package:honyakuai/features/projects/presentation/project_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp;
  late AppDatabase db;
  late ProviderContainer c;

  setUp(() async {
    BookPaths.clear();
    tmp = await Directory.systemTemp.createTemp('add_text_file_test');
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    SharedPreferences.setMockInitialValues({});
    c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        databaseProvider.overrideWithValue(db),
        ownBookFilesProvider.overrideWithValue(
          OwnBookFiles(
            documents: () async => Directory('${tmp.path}/docs'),
            support: () async => Directory('${tmp.path}/support'),
          ),
        ),
      ],
    );
  });
  tearDown(() async {
    c.dispose();
    await db.close();
    await tmp.delete(recursive: true);
  });

  test('a text file becomes a book with its chapters and language', () async {
    final file = File('${tmp.path}/小さな本.txt');
    await file.writeAsString(
      '第一章　朝\n\n${'　朝が来た。鳥が鳴いている。\n' * 20}\n第二章　夜\n\n　夜になった。\n',
    );
    final book = await c
        .read(projectControllerProvider)
        .addFileTo(null, file.path, inputStyle: 'text');

    expect(book.title, '小さな本');
    expect(book.epubPath, isNull);
    expect(book.language, 'ja');
    final chapters = await db.chaptersDao.getChaptersByBook(book.id);
    expect(chapters.map((ch) => ch.title), ['第一章　朝', '第二章　夜']);
  });

  test('a file without text is not added, nor a series for it', () async {
    final file = File('${tmp.path}/empty.txt');
    await file.writeAsString('\n \n');
    final before = await db.projectsDao.getProjects();
    await expectLater(
      c.read(projectControllerProvider).addFileTo(null, file.path),
      throwsA(isA<UnreadableBookException>()),
    );
    expect(await db.booksDao.getAllBooks(), isEmpty);
    expect(await db.projectsDao.getProjects(), hasLength(before.length));
  });
}
