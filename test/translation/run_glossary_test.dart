import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

const _path = '/books/glossary-run.html';

mpa.ToolTurn _answer(
  String id,
  String text,
  List<Map<String, Object?>> entries,
) => mpa.ToolTurn(
  toolCalls: [
    mpa.ToolCall(
      id: id,
      name: 'submit_translation',
      arguments: {
        'pages': {'p0': text},
        'glossary_entries': entries,
      },
    ),
  ],
);

Map<String, Object?> _entry(
  String term,
  String english, {
  String? reading,
  String? gender,
  String? notes,
}) => {
  'term': term,
  'preferred_en': english,
  'reading': reading,
  'gender': gender,
  'notes': notes,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a run keeps the English a term has, and fills in readings and '
      'gender as it learns them', () async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    final project = await db
        .into(db.projects)
        .insert(
          ProjectsCompanion.insert(name: 'Series', createdAt: DateTime(2026)),
        );
    final bookId = bookIdForPath(_path);
    await db.seedBook(bookId, title: '本', projectId: project);
    await db.customStatement("UPDATE books SET input_style = 'syosetu_html'");
    await db.seedChapter(bookId, 0, [('{野中|のなか}と{柚希|ゆき}が来た。', null)]);
    await db.seedChapter(bookId, 1, [('柚希と桜井が笑った。', null)]);
    await db.glossaryDao.upsertEntry(
      GlossaryEntriesCompanion.insert(
        term: '野中',
        preferredEn: 'Nonaka',
        aliases: const [],
        updatedAt: DateTime(2026),
        projectId: Value(project),
      ),
    );
    final backend = QueueBackend([
      _answer('1', '⟦1⟧ Nonaka and Yuki came over.', [
        _entry('野中', 'Nonnaka', gender: 'male'),
        // The author printed another reading over it.
        _entry('柚希', 'Yuki', reading: 'ゆずき'),
        _entry('桜井', 'Sakurai'),
      ]),
      _answer('2', '⟦1⟧ Yuki and Sakurai laughed.', [
        _entry('柚希', 'Yuki', gender: 'female'),
        _entry('桜井', 'Sakurai', reading: 'さくらい', gender: 'male'),
      ]),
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
    });

    await container
        .read(translationStateProvider.notifier)
        .startTranslation(
          epubPath: _path,
          yamlPath: null,
          selectedChapterIndices: const [0, 1],
          translateMetadata: false,
        );

    expect(container.read(lastTranslationRunStatsProvider)!.failures, isEmpty);
    final entries = {
      for (final e in await db.glossaryDao.getProjectUserEntries(project))
        e.term: (e.preferredEn, e.reading, e.gender),
    };
    expect(entries, {
      '野中': ('Nonaka', 'のなか', 'male'),
      '柚希': ('Yuki', 'ゆき', 'female'),
      '桜井': ('Sakurai', 'さくらい', 'male'),
    });
  });
}
