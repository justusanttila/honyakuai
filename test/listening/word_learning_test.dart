import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/beta.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/listening/domain/word_learning.dart';
import 'package:honyakuai/features/listening/listening_providers.dart';
import 'package:honyakuai/features/listening/readings_after_run.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:read_aloud/read_aloud.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

class _Ready extends VoiceFilesNotifier {
  @override
  VoiceFiles build() => const VoiceFiles(missing: 0);

  @override
  Future<VoiceFiles> look({String? error}) async => state;
}

void main() {
  late AppDatabase db;
  late int series;
  late WordReadings readings;
  late WordLearning names;

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    series = await db.projectsDao.createProject('Saga');
    await db.seedBook('book', projectId: series);
    readings = WordReadings();
    names = (await WordLearning.ofBook(db, 'book', readings))!;
  });
  tearDown(() async {
    names.dispose();
    await db.close();
  });

  UnknownWord word(String text) => UnknownWord(text, '$text left.');
  String? said(String word) => readings.of(word, EnglishAccent.american);

  /// Gives [answers] in turn and keeps what it was asked.
  (ReadingModel, List<String>) scripted(List<String> answers) {
    final asked = <String>[];
    Future<String> model(
      String system,
      String user, {
      required int maxTokens,
      Object? cancelToken,
    }) async {
      asked.add(user);
      return answers[asked.length - 1];
    }

    return (model, asked);
  }

  test('a word without a usable answer is asked for once more, then left to '
      'the guess and not asked for again', () async {
    final (model, asked) = scripted([
      '1 | Kael | kˈAl\n2 | Ysolde | ???',
      'I am not sure.',
    ]);
    await names.learn([word('Kael'), word('Ysolde')], model);
    expect(asked, hasLength(2));
    expect(asked.last, isNot(contains('Kael')));
    expect(said('Kael'), 'kˈAl');
    expect(said('Ysolde'), isNull);
    expect(names.missing([word('KAEL'), word('Ysolde')]), isEmpty);
  });

  test('two chapters that share a name ask for it once', () async {
    final (model, asked) = scripted(['1 | Kael | kˈAl', '1 | Ren | ɹˈɛn']);
    await Future.wait([
      names.learn([word('Kael')], model),
      names.learn([word('Kael'), word('Ren')], model),
    ]);
    expect(asked, hasLength(2));
    expect(asked.last, '1 | Ren | Ren left.');
  });

  test('a model that can’t do it leaves the words to be asked again', () async {
    final words = [for (final c in 'abcde'.split('')) word('Kae$c')];
    final (model, _) = scripted(['Sorry.', 'Sorry.', '1 | Kael | kˈAl']);
    await expectLater(names.learn(words, model), throwsA(isA<UselessAnswer>()));
    expect(names.missing(words), hasLength(5));
    // And it doesn't stand in the way of the next.
    await names.learn([word('Kael')], model);
    expect(said('Kael'), 'kˈAl');
  });

  test('the glossary says what a name is in the original', () async {
    await db.glossaryDao.upsertEntry(
      GlossaryEntriesCompanion.insert(
        term: '白銀 剣',
        preferredEn: 'Shirogane Tsurugi',
        reading: const Value('しろがね'),
        aliases: const [],
        updatedAt: DateTime(2026),
        projectId: Value(series),
      ),
    );
    final (model, asked) = scripted(['1 | Shirogane | ʃˌiɹOɡˈɑnA']);
    await names.learn([word('Shirogane')], model);
    expect(asked.single, contains('"Shirogane Tsurugi" is 白銀 剣 (しろがね)'));
  });

  test('asked again, the AI replaces what the user wrote', () async {
    await names.correct('Kael', symbols: 'kˈIl', respelling: 'kyle');
    expect(said('Kael'), 'kˈIl');
    final saved = (await db.wordReadingsDao.ofSeries(series)).single;
    final (model, asked) = scripted(['No idea.', '1 | Kael | kˈAl']);
    expect(await names.askAgain(saved, model), isFalse);
    expect(said('Kael'), 'kˈIl');
    expect(await names.askAgain(saved, model), isTrue);
    expect(asked.last, contains('kyle'));
    expect(said('Kael'), 'kˈAl');
  });

  test('a word only tried out isn’t kept', () async {
    await names.correct('Kael', symbols: 'kˈIl', respelling: 'kyle');
    names.tryOut('Kael', 'kˈAl');
    expect(said('Kael'), 'kˈAl');
    names.forget();
    expect(said('Kael'), 'kˈIl');
  });

  group('after a translation', () {
    late QueueBackend backend;
    late ProviderContainer container;

    setUp(() async {
      betaForTesting = {'listening'};
      SharedPreferences.setMockInitialValues({});
      backend = QueueBackend([], texts: ['1 | Kael | kˈAl']);
      await db.seedChapter('book', 0, [('文。', 'Ysolde waited.')]);
      await db.seedChapter('book', 1, [('文。', 'Kael left.')]);
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          databaseProvider.overrideWithValue(db),
          voiceFilesProvider.overrideWith(_Ready.new),
          aiServiceProvider.overrideWithValue(
            AIService(
              apiKey: 'k',
              provider: AIProvider.openrouter,
              model: 'm',
              backend: backend,
            ),
          ),
          unknownWordFinderProvider.overrideWithValue(
            (_) async =>
                (text) async => [
                  for (final name in ['Kael', 'Ysolde'])
                    if (text.contains(name)) UnknownWord(name, text),
                ],
          ),
        ],
      );
      container.listen(readingsAfterRunProvider, (_, _) {});
    });
    tearDown(() {
      container.dispose();
      betaForTesting = null;
    });

    Future<void> finish({bool stopped = false}) async {
      container
          .read(lastTranslationRunStatsProvider.notifier)
          .state = TranslationRunStats(
        duration: Duration.zero,
        sentTokens: 0,
        receivedTokens: 0,
        completedBatches: 1,
        totalBatches: 1,
        wasStopped: stopped,
        bookId: 'book',
        translatedChapters: const {1},
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }

    test(
      'nothing is asked unless the user chose that, nor after Stop',
      () async {
        await finish();
        container.read(listeningSettingsProvider.notifier).askAi(true);
        await finish(stopped: true);
        expect(backend.textRequests, isEmpty);
      },
    );

    test('the names in the chapters it translated are learned', () async {
      container.read(listeningSettingsProvider.notifier).askAi(true);
      await finish();
      expect(backend.textRequests, hasLength(1));
      final saved = (await db.wordReadingsDao.ofSeries(series)).single;
      expect((saved.word, saved.symbols), ('Kael', 'kˈAl'));

      // The next round has nothing new.
      await finish();
      expect(backend.textRequests, hasLength(1));
    });
  });
}
