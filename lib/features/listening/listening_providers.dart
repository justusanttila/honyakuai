import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:read_aloud/read_aloud.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/database/daos/favorite_voices_dao.dart';
import '../../core/providers/database_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../services/app_logger.dart';
import '../../services/background_work.dart';
import 'data/speech_output.dart';
import 'domain/listening_settings.dart';
import 'presentation/voice_menu.dart' show VoiceFilter;

/// The voice and speed, the same for every book. Kept on the device: another
/// may be too slow for its own voices.
class ListeningSettingsNotifier extends Notifier<ListeningSettings> {
  static const key = 'listening_settings';

  @override
  ListeningSettings build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(key);
    if (raw == null) return const ListeningSettings();
    try {
      return ListeningSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const ListeningSettings();
    }
  }

  void update({String? voice, double? speed}) =>
      _set(state.copyWith(voice: voice, speed: speed));

  /// Whether the voice starts the sentence again after a pause.
  void goBack(bool goesBack) => _set(state.copyWith(goesBack: goesBack));

  /// Puts the voice [id] first in the lists, or back in its place.
  Future<void> favor(String id, {required bool favorite}) async {
    if (!_isOwn(id)) {
      final dao = ref.read(databaseProvider).favoriteVoicesDao;
      return favorite ? dao.add(id) : dao.remove(id);
    }
    _set(
      state.copyWith(
        favorites: favorite
            ? {...state.favorites, id}
            : ({...state.favorites}..remove(id)),
      ),
    );
  }

  bool _isOwn(String id) => state.ownVoices.any((voice) => voice.id == id);

  /// Gives the library the favorites that an earlier build kept here.
  Future<void> _handOver(FavoriteVoicesDao dao) async {
    final others = {
      for (final id in state.favorites)
        if (!_isOwn(id)) id,
    };
    if (others.isEmpty) return;
    for (final id in others) {
      await dao.add(id);
    }
    if (!ref.mounted) return;
    _set(state.copyWith(favorites: state.favorites.difference(others)));
  }

  void addOwn(String id, String name) => _set(state.withOwn(id, name));
  void removeOwn(String id) => _set(state.withoutOwn(id));

  /// Has [service] make the voice, or the device when it is null. The first
  /// time a service is used it reads with Kokoro, which is cheap everywhere,
  /// or else with its cheapest voice.
  Future<void> use(OnlineSpeechService? service) async {
    _set(state.copyWith(service: () => service));
    if (service == null || state.online[service] != null) return;
    final List<OnlineSpeechModel> models;
    try {
      models = await ref.read(onlineModelsProvider(service).future);
    } catch (_) {
      // The sheet says it.
      return;
    }
    if (!ref.mounted || state.online[service] != null) return;
    final model =
        models.where((m) => m.id.contains('kokoro')).firstOrNull ??
        models.firstOrNull;
    if (model != null) chooseOnline(service, model, model.voices.first);
  }

  void chooseOnline(
    OnlineSpeechService service,
    OnlineSpeechModel model,
    SpeechVoice voice,
  ) => _set(
    state.copyWith(
      online: {...state.online, service: (model: model, voice: voice)},
    ),
  );

  void _set(ListeningSettings settings) {
    state = settings;
    unawaited(
      ref
          .read(sharedPreferencesProvider)
          .setString(key, jsonEncode(settings.toJson())),
    );
  }
}

final listeningSettingsProvider =
    NotifierProvider<ListeningSettingsNotifier, ListeningSettings>(
      ListeningSettingsNotifier.new,
    );

/// The voices that come first in the lists: those of the library, the same on
/// every device, and the user's own on this one.
final favoriteVoicesProvider = Provider<Set<String>>(
  (ref) => {
    ...?ref.watch(_syncedFavoritesProvider).value,
    ...ref.watch(listeningSettingsProvider.select((s) => s.favorites)),
  },
);

final _syncedFavoritesProvider = StreamProvider<Set<String>>((ref) async* {
  final dao = ref.watch(databaseProvider).favoriteVoicesDao;
  await ref.read(listeningSettingsProvider.notifier)._handOver(dao);
  yield* dao.watchAll();
});

/// What the list of voices is narrowed to, until the app is closed.
final voiceFilterProvider = Provider((ref) => VoiceFilter());

/// The downloaded voices, shared by the device's accounts and left out of
/// backups: they can be downloaded again.
final voiceStoreProvider = FutureProvider<ModelStore>(
  (ref) async => ModelStore(
    Directory(p.join((await getApplicationSupportDirectory()).path, 'voices')),
  ),
);

/// Makes the voice of a reader.
final speechOutputProvider = Provider<SpeechOutput Function()>(
  (ref) =>
      () => VoiceOutput(
        store: () => ref.read(voiceStoreProvider.future),
        apiKey: (service) =>
            ref.read(settingsServiceProvider).getApiKeyFor(service.id),
      ),
);

/// The voices a service has, with their prices.
final onlineModelsProvider =
    FutureProvider.family<List<OnlineSpeechModel>, OnlineSpeechService>(
      (ref, service) => OnlineSpeechModel.of(service),
      // The sheet has a button for it.
      retry: (_, _) => null,
    );

/// The user's key for a service, empty without one. It is the same key that
/// translates with that provider.
final voiceKeyProvider = FutureProvider.autoDispose
    .family<String, OnlineSpeechService>(
      (ref, service) async =>
          await ref.watch(settingsServiceProvider).getApiKeyFor(service.id) ??
          '',
    );

/// Stores [key] for [service], for translating too.
Future<void> saveVoiceKey(
  WidgetRef ref,
  OnlineSpeechService service,
  String key,
) async {
  final translates = ref.read(aiProviderProvider) == service.id;
  final current = ref.read(apiKeyProvider.notifier);
  await ref.read(settingsServiceProvider).setApiKeyFor(service.id, key);
  if (translates) current.state = key;
  if (!ref.context.mounted) return;
  ref
    ..invalidate(backendsWithKeysProvider)
    ..invalidate(voiceKeyProvider(service));
}

/// Whether the voices are on the device, and how their download is doing.
class VoiceFiles {
  const VoiceFiles({this.missing, this.progress, this.error});

  /// How many bytes are still to be downloaded; null until that is known.
  final int? missing;

  /// How much of the download is done, from 0 to 1, while there is one.
  final double? progress;
  final String? error;

  bool get isReady => missing == 0;
  bool get isDownloading => progress != null;
}

/// Downloads the voices, going on when the sheet that started it is closed.
class VoiceFilesNotifier extends Notifier<VoiceFiles> {
  @override
  VoiceFiles build() {
    unawaited(look());
    unawaited(_deleteOld());
    unawaited(_forgetLost());
    return const VoiceFiles();
  }

  Future<ModelStore> get _store => ref.read(voiceStoreProvider.future);

  /// Frees the space of Kokoro, which earlier builds read with.
  Future<void> _deleteOld() async {
    try {
      await (await _store).delete(SpeechModel.kokoro);
    } catch (e, st) {
      AppLogger().e('Deleting the old voices failed', error: e, stackTrace: st);
    }
  }

  /// Adds a voice of the user's own from its [file], and gives back its id.
  /// Throws a [FormatException] when the file isn't one.
  Future<String> addVoice(String name, Uint8List file) async {
    // Never one that was used before: the speech made with a voice is kept
    // by its id.
    final id = 'own-${DateTime.now().microsecondsSinceEpoch}';
    await (await _store).addVoice(deviceSpeechModel, id, file);
    ref.read(listeningSettingsProvider.notifier).addOwn(id, name);
    return id;
  }

  Future<void> removeVoice(String id) async {
    ref.read(listeningSettingsProvider.notifier).removeOwn(id);
    try {
      await (await _store).removeVoice(deviceSpeechModel, id);
    } catch (e, st) {
      AppLogger().e('Deleting a voice failed', error: e, stackTrace: st);
    }
  }

  /// The settings may come from the backup of another device, which has no
  /// voices in it.
  Future<void> _forgetLost() async {
    final own = ref.read(listeningSettingsProvider).ownVoices;
    if (own.isEmpty) return;
    try {
      final store = await _store;
      for (final voice in own) {
        if (await store.hasVoice(deviceSpeechModel, voice.id)) continue;
        if (!ref.mounted) return;
        ref.read(listeningSettingsProvider.notifier).removeOwn(voice.id);
      }
    } catch (e, st) {
      AppLogger().e('Looking for own voices failed', error: e, stackTrace: st);
    }
  }

  /// Looks at what is on the disk.
  Future<VoiceFiles> look({String? error}) async {
    VoiceFiles found;
    try {
      final missing = await (await _store).bytesMissing(deviceSpeechModel);
      found = VoiceFiles(missing: missing, error: error);
    } catch (e, st) {
      AppLogger().e('Looking for the voices failed', error: e, stackTrace: st);
      found = VoiceFiles(error: error ?? '$e');
    }
    if (!ref.mounted) return found;
    if (state.isDownloading) return state;
    return state = found;
  }

  Future<void> download() async {
    if (state.isDownloading) return;
    final missing = state.missing;
    state = VoiceFiles(missing: missing, progress: 0);
    BackgroundWork.instance.hold(this, 'Downloading the voices');
    String? error;
    try {
      await for (final progress in (await _store).download(deviceSpeechModel)) {
        state = VoiceFiles(missing: missing, progress: progress.fraction);
      }
    } on DownloadCancelled {
      // What came is kept for the next time.
    } catch (e, st) {
      AppLogger().e('Downloading the voices failed', error: e, stackTrace: st);
      error = 'The download stopped: $e. It goes on from here next time.';
    } finally {
      BackgroundWork.instance.release(this);
    }
    state = VoiceFiles(missing: missing);
    await look(error: error);
  }

  Future<void> cancel() async => (await _store).cancel(deviceSpeechModel);

  Future<void> delete() async {
    String? error;
    try {
      await (await _store).delete(deviceSpeechModel);
    } catch (e, st) {
      AppLogger().e('Deleting the voices failed', error: e, stackTrace: st);
      error = 'The voices could not be deleted: $e';
    }
    await look(error: error);
  }
}

final voiceFilesProvider = NotifierProvider<VoiceFilesNotifier, VoiceFiles>(
  VoiceFilesNotifier.new,
);
