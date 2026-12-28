import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/queue_backend.dart';
import 'helpers/tiny_epub.dart';

/// Runs from an EPUB file no one opened before to stored translations, with
/// only the model scripted.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a file is read, translated and stored; a paragraph the model left '
      'out is asked for again, and only that one', () async {
    final folder = await Directory.systemTemp.createTemp('start_translation');
    final path = '${folder.path}/tiny.epub';
    await writeTinyEpub(path);
    // The book's pictures are kept in the app's folder.
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(paths, (_) async => folder.path);
    addTearDown(() => messenger.setMockMethodCallHandler(paths, null));
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    // Paragraphs are numbered through the request, and the picture of the
    // first chapter isn't sent.
    final walked = List.filled(40, 'He walked.').join(' ');
    final night = List.filled(40, 'Night came.').join(' ');
    final backend = QueueBackend([
      submit(
        '1',
        {'p0': '⟦1⟧ Morning came.', 'p1': '⟦3⟧ $night'},
        titles: {'1': 'Chapter One', '2': 'Chapter Two'},
      ),
      submit('2', {'p0': '⟦2⟧ $walked'}),
    ]);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        aiServiceProvider.overrideWithValue(
          AIService(
            apiKey: 'k',
            provider: AIProvider.venice,
            model: 'm',
            backend: backend,
          ),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
      await folder.delete(recursive: true);
    });

    Future<void> start() => container
        .read(translationStateProvider.notifier)
        .startTranslation(
          epubPath: path,
          yamlPath: null,
          selectedChapterIndices: const [0, 1],
          translateMetadata: false,
        );
    final run = start();
    // From the first moment on, so that no second run starts beside it.
    expect(container.read(isTranslatingProvider), isTrue);
    await run;

    final stats = container.read(lastTranslationRunStatsProvider)!;
    expect(stats.failures.map((f) => f.message), isEmpty);
    expect(backend.requests, hasLength(2));
    expect(backend.turns, isEmpty);
    final chapters = await db.chapterTexts(bookIdForPath(path));
    expect(
      [
        for (final chapter in chapters)
          [for (final p in chapter.paragraphs) p.translation],
      ],
      [
        ['Morning came.', '{{IMG:0}}', walked],
        [night],
      ],
    );
    // The titles are the ones of the file's table of contents.
    expect(chapters.map((c) => (c.title, c.translatedTitle)), [
      ('第一章', 'Chapter One'),
      ('第二章', 'Chapter Two'),
    ]);
    final asked = backend.requests.last.last.content;
    expect(asked, contains('⟦2⟧'));
    expect(asked, isNot(contains('⟦1⟧')));
  });
}
