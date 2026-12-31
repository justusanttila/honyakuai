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
import 'data/voice_recorder.dart';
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
    if (!state.isOnlyHere(id)) {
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

  /// Gives the library the favorites that an earlier build kept here.
  Future<void> _handOver(FavoriteVoicesDao dao) async {
    final others = {
      for (final id in state.favorites)
        if (!state.isOnlyHere(id)) id,
    };
    if (others.isEmpty) return;
    for (final id in others) {
      await dao.add(id);
    }
    if (!ref.mounted) return;
    _set(state.copyWith(favorites: state.favorites.difference(others)));
  }

  /// Has [model] make the voice when the device does it.
  void useOnDevice(SpeechModel model) => _set(state.onDevice(model));

  void addOwn(String id, String name) => _set(state.withOwn(id, name));
  void addCopied(String id, String name) => _set(state.withCopied(id, name));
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

/// Records whoever's voice is copied.
final voiceRecorderProvider = Provider<VoiceRecorder>(
  (ref) => DeviceVoiceRecorder(),
);

/// The voices a service has, with their prices.
final onlineModelsProvider =
    FutureProvider.family<List<OnlineSpeechModel>, OnlineSpeechService>(
      (ref, service) => OnlineSpeechModel.of(service),
      // The sheet has a button for it.
      retry: (_, _) => null,
    );

/// The voices that the open library has for a model, copied from recordings on
/// any of the user's devices.
final copiedVoicesProvider =
    StreamProvider.family<List<({String id, String name})>, String>((
      ref,
      model,
    ) {
      // While another library opens, an empty one stands in for it, and no
      // voice is gone because of that.
      final isSwitching =
          ref.watch(openLibraryProvider) == null &&
          ref.watch(accountStorageProvider) != null;
      final db = ref.watch(databaseProvider);
      return isSwitching
          ? const Stream.empty()
          : db.copiedVoicesDao.watch(model);
    });

/// Copies voices, and makes them again on the other devices.
class VoiceMaker {
  const VoiceMaker();

  Future<Uint8List> copy(
    SpeechModel model,
    ModelStore store,
    String id,
    SpeechAudio recording,
  ) => copyVoice(model, store, id, recording);

  Future<void> build(
    SpeechModel model,
    ModelStore store,
    String id,
    Uint8List heard,
  ) => buildVoice(model, store, id, heard);
}

final voiceMakerProvider = Provider((ref) => const VoiceMaker());

/// The name of the voice that is being made because another device copied it.
class ArrivingVoiceNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? name) => state = name;
}

final arrivingVoiceProvider = NotifierProvider<ArrivingVoiceNotifier, String?>(
  ArrivingVoiceNotifier.new,
);

/// Whether the voices of a model are on the device, and how their download is doing.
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

/// Downloads the voices of [model], going on when the sheet that started it is
/// closed.
class VoiceFilesNotifier extends Notifier<VoiceFiles> {
  VoiceFilesNotifier(this.model);

  final SpeechModel model;

  @override
  VoiceFiles build() {
    unawaited(look());
    if (model.id == deviceSpeechModel.id) {
      unawaited(_deleteOld());
    }
    unawaited(_forgetLost());
    if (model.copiesVoices) {
      ref.listen(copiedVoicesProvider(model.id), (_, next) {
        if (next case AsyncData(isLoading: false, :final value)) follow(value);
      }, fireImmediately: true);
    }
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

  /// Adds a voice that the device copies from a [recording], and gives back its
  /// id. What it copies with is downloaded the first time, and [onDownload]
  /// hears how much of that is done. Throws [RecordingTooShort] when there is
  /// too little speech, and [DownloadCancelled] after [cancel].
  Future<String> addCopy(
    String name,
    SpeechAudio recording, {
    void Function(double? done)? onDownload,
  }) async {
    final store = await _store;
    BackgroundWork.instance.hold(this, 'Copying a voice');
    try {
      if (!await store.hasCopier(model)) {
        await for (final progress in store.downloadCopier(model)) {
          onDownload?.call(progress.fraction);
        }
        onDownload?.call(null);
      }
      final id = 'copied-${DateTime.now().microsecondsSinceEpoch}';
      final heard = await ref
          .read(voiceMakerProvider)
          .copy(model, store, id, recording);
      await ref
          .read(databaseProvider)
          .copiedVoicesDao
          .add(id, model: model.id, name: name, heard: heard);
      ref.read(listeningSettingsProvider.notifier).addCopied(id, name);
      return id;
    } finally {
      BackgroundWork.instance.release(this);
    }
  }

  /// Deletes a voice of the user's, and one that the library has from their
  /// other devices too.
  Future<void> removeVoice(String id) async {
    final isEverywhere = ref
        .read(listeningSettingsProvider)
        .libraryVoices
        .contains(id);
    ref.read(listeningSettingsProvider.notifier).removeOwn(id);
    if (isEverywhere) {
      final db = ref.read(databaseProvider);
      await db.copiedVoicesDao.remove(id);
      await db.favoriteVoicesDao.remove(id);
    }
    await _deleteFile(id);
  }

  Future<void> _deleteFile(String id) async {
    try {
      await (await _store).removeVoice(model, id);
    } catch (e, st) {
      AppLogger().e('Deleting a voice failed', error: e, stackTrace: st);
    }
  }

  /// The voices the library had last, while they wait to be gone through.
  List<({String id, String name})>? _toFollow;
  bool _follows = false;

  /// Those that could not be made, which aren't tried again until the app
  /// starts anew.
  final _failed = <String>{};

  /// Has the device read with the voices that the [library] has: makes those
  /// that came from another device, and deletes those that are gone.
  Future<void> follow(List<({String id, String name})> library) async {
    _toFollow = library;
    if (_follows) return;
    _follows = true;
    try {
      while (_toFollow != null && ref.mounted) {
        final next = _toFollow!;
        _toFollow = null;
        await _followOnce(next);
      }
    } catch (e, st) {
      AppLogger().e('Following the voices failed', error: e, stackTrace: st);
    } finally {
      _follows = false;
      if (ref.mounted) ref.read(arrivingVoiceProvider.notifier).set(null);
    }
  }

  Future<void> _followOnce(List<({String id, String name})> library) async {
    final store = await _store;
    if (!ref.mounted) return;
    final settings = ref.read(listeningSettingsProvider.notifier);
    final before = ref.read(listeningSettingsProvider);
    for (final id in before.libraryVoices) {
      if (library.any((voice) => voice.id == id)) continue;
      settings.removeOwn(id);
      await _deleteFile(id);
    }
    // It goes on once they are downloaded.
    if (!await store.isDownloaded(model)) return;
    for (final (:id, :name) in library) {
      if (!ref.mounted) return;
      if (_failed.contains(id)) continue;
      final dao = ref.read(databaseProvider).copiedVoicesDao;
      if (!await store.hasVoice(model, id)) {
        final heard = await dao.heardOf(id);
        if (heard == null || !ref.mounted) continue;
        ref.read(arrivingVoiceProvider.notifier).set(name);
        try {
          await ref.read(voiceMakerProvider).build(model, store, id, heard);
        } catch (e, st) {
          AppLogger().e('Making a voice failed', error: e, stackTrace: st);
          _failed.add(id);
          continue;
        }
        // Deleted meanwhile, or another library is open.
        if (await dao.heardOf(id) == null) {
          await _deleteFile(id);
          continue;
        }
      }
      if (!ref.mounted) return;
      final now = ref.read(listeningSettingsProvider);
      if (now.libraryVoices.contains(id) &&
          now.copiedVoices.any((voice) => voice.id == id)) {
        continue;
      }
      settings.addCopied(id, name);
    }
  }

  /// The settings may come from the backup of another device, which has no
  /// voices in it. Those that the library has are made again ([follow]).
  Future<void> _forgetLost() async {
    final settings = ref.read(listeningSettingsProvider);
    final own = model.id == deviceSpeechModel.id
        ? settings.ownVoices
        : settings.copiedVoices;
    if (own.isEmpty) return;
    try {
      final store = await _store;
      for (final voice in own) {
        if (settings.libraryVoices.contains(voice.id)) continue;
        if (await store.hasVoice(model, voice.id)) continue;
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
      final missing = await (await _store).bytesMissing(model);
      found = VoiceFiles(missing: missing, error: error);
    } catch (e, st) {
      AppLogger().e('Looking for the voices failed', error: e, stackTrace: st);
      found = VoiceFiles(error: error ?? '$e');
    }
    if (!ref.mounted) return found;
    if (state.isDownloading) return state;
    return state = found;
  }

  /// Downloads what is missing. The voices are then the ones that the device
  /// reads with, as that is what they were wanted for.
  Future<void> download() async {
    if (state.isDownloading) return;
    final missing = state.missing;
    state = VoiceFiles(missing: missing, progress: 0);
    BackgroundWork.instance.hold(this, 'Downloading the voices');
    String? error;
    try {
      await for (final progress in (await _store).download(model)) {
        state = VoiceFiles(missing: missing, progress: progress.fraction);
      }
      ref.read(listeningSettingsProvider.notifier).useOnDevice(model);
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
    if (!ref.mounted || !model.copiesVoices) return;
    if (ref.read(copiedVoicesProvider(model.id)).value case final library?) {
      await follow(library);
    }
  }

  Future<void> cancel() async => (await _store).cancel(model);

  /// Deletes them. The usual model takes the place of another one.
  Future<void> delete() async {
    String? error;
    final settings = ref.read(listeningSettingsProvider);
    if (settings.device.id == model.id) {
      ref
          .read(listeningSettingsProvider.notifier)
          .useOnDevice(deviceSpeechModel);
    }
    try {
      await (await _store).delete(model);
    } catch (e, st) {
      AppLogger().e('Deleting the voices failed', error: e, stackTrace: st);
      error = 'The voices could not be deleted: $e';
    }
    await look(error: error);
  }
}

final voiceFilesProvider =
    NotifierProvider.family<VoiceFilesNotifier, VoiceFiles, SpeechModel>(
      VoiceFilesNotifier.new,
    );
