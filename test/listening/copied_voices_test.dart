import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/beta.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/listening/domain/listening_settings.dart';
import 'package:honyakuai/features/listening/listening_providers.dart';
import 'package:read_aloud/read_aloud.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The files of the voices, without a model.
class _Store extends ModelStore {
  _Store() : super(Directory('nowhere'));

  bool downloaded = true;
  final voices = <String>{};

  @override
  Future<bool> isDownloaded(SpeechModel model) async => downloaded;

  @override
  Future<int> bytesMissing(SpeechModel model) async => downloaded ? 0 : 1;

  @override
  Stream<DownloadProgress> download(SpeechModel model) {
    downloaded = true;
    return const Stream.empty();
  }

  @override
  Future<bool> hasCopier(SpeechModel model) async => true;

  @override
  Future<bool> hasVoice(SpeechModel model, String id) async =>
      voices.contains(id);

  @override
  Future<void> removeVoice(SpeechModel model, String id) async =>
      voices.remove(id);
}

class _Maker implements VoiceMaker {
  _Maker(this.store);

  final _Store store;
  final built = <String>[];

  @override
  Future<Uint8List> copy(
    SpeechModel model,
    ModelStore _,
    String id,
    SpeechAudio recording,
  ) async {
    store.voices.add(id);
    return Uint8List.fromList([1, 2]);
  }

  @override
  Future<void> build(
    SpeechModel model,
    ModelStore _,
    String id,
    Uint8List heard,
  ) async {
    built.add(id);
    if (heard.isEmpty) throw const FormatException('Not a copied voice');
    store.voices.add(id);
  }
}

void main() {
  late AppDatabase db;
  late _Store store;
  late _Maker maker;
  late ProviderContainer container;
  const model = SpeechModel.pocket;

  setUp(() {
    betaForTesting = {'pocket'};
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    store = _Store();
    maker = _Maker(store);
  });
  tearDown(() async {
    betaForTesting = null;
    container.dispose();
    await db.close();
  });

  Future<void> open([ListeningSettings? settings]) async {
    SharedPreferences.setMockInitialValues({
      if (settings != null)
        ListeningSettingsNotifier.key: jsonEncode(settings.toJson()),
    });
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        voiceStoreProvider.overrideWith((ref) async => store),
        voiceMakerProvider.overrideWithValue(maker),
      ],
    );
    container.listen(voiceFilesProvider(model), (_, _) {});
  }

  ListeningSettings settings() => container.read(listeningSettingsProvider);
  List<String> names() => [
    for (final voice in settings().copiedVoices) voice.name,
  ];
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 60));
  Future<void> arrive(String id, String name, {List<int> heard = const [1]}) =>
      db.copiedVoicesDao.add(
        id,
        model: model.id,
        name: name,
        heard: Uint8List.fromList(heard),
      );

  test('a voice of another device is made here, and deleted with it', () async {
    await open();
    await arrive('copied-1', 'Grandpa');
    await settle();
    expect(names(), ['Grandpa']);
    expect(store.voices, {'copied-1'});
    expect(container.read(arrivingVoiceProvider), isNull);

    container.read(listeningSettingsProvider.notifier)
      ..useOnDevice(model)
      ..update(voice: 'copied-1');
    await db.copiedVoicesDao.remove('copied-1');
    await settle();
    expect(names(), isEmpty);
    expect(store.voices, isEmpty);
    expect(settings().voice, 'anna');
  });

  test('it waits until the model is downloaded', () async {
    store.downloaded = false;
    await open();
    await arrive('copied-1', 'Grandpa');
    await settle();
    expect(maker.built, isEmpty);
    await container.read(voiceFilesProvider(model).notifier).download();
    await settle();
    expect(names(), ['Grandpa']);
  });

  test('one copied here goes to the library, and leaves it when it is '
      'removed', () async {
    await open();
    final files = container.read(voiceFilesProvider(model).notifier);
    final id = await files.addCopy('Me', SpeechAudio(Float32List(1), 24000));
    await settle();
    expect(await db.copiedVoicesDao.heardOf(id), [1, 2]);
    expect(names(), ['Me']);
    expect(maker.built, isEmpty);
    await container
        .read(listeningSettingsProvider.notifier)
        .favor(id, favorite: true);
    expect(await db.favoriteVoicesDao.watchAll().first, {id});

    await files.removeVoice(id);
    await settle();
    expect(await db.copiedVoicesDao.heardOf(id), null);
    expect(await db.favoriteVoicesDao.watchAll().first, isEmpty);
    expect(names(), isEmpty);
    expect(store.voices, isEmpty);
  });

  test('after a backup from another device the voices are made again, and one '
      'that was only there is forgotten', () async {
    await arrive('copied-1', 'Grandpa');
    await open(
      ListeningSettings.fromJson({
        'copiedVoices': [
          {'id': 'copied-0', 'name': 'Of build 41'},
          {'id': 'copied-1', 'name': 'Grandpa'},
        ],
        'libraryVoices': ['copied-1'],
      }),
    );
    await settle();
    expect(names(), ['Grandpa']);
    expect(store.voices, {'copied-1'});
  });

  test('one that can’t be made doesn’t hold up the others', () async {
    await arrive('copied-1', 'Newer', heard: []);
    await arrive('copied-2', 'Grandpa');
    await open();
    await settle();
    expect(names(), ['Grandpa']);
    await arrive('copied-3', 'Me');
    await settle();
    expect(names(), ['Grandpa', 'Me']);
    expect(maker.built, ['copied-1', 'copied-2', 'copied-3']);
  });
}
