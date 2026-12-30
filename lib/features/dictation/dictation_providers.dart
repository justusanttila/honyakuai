import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:speech_input/speech_input.dart';

import '../../core/providers/settings_provider.dart';
import '../../services/app_logger.dart';
import '../../services/background_work.dart';
import 'dictation_beta.dart';
import 'domain/dictation_settings.dart';

/// Who writes down speech. Kept on the device: another may not have the model,
/// or the key.
class DictationSettingsNotifier extends Notifier<DictationSettings> {
  static const key = 'dictation_settings';

  @override
  DictationSettings build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(key);
    if (raw == null) return const DictationSettings();
    try {
      return DictationSettings.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return const DictationSettings();
    }
  }

  /// Has [service] write down speech, or the device when it is null. The
  /// first time a service is used it is with Whisper, which is cheap and
  /// heard the names in a novel best, or else with its cheapest model.
  Future<void> use(OnlineDictationService? service) async {
    _set(state.copyWith(service: () => service));
    if (service == null || state.models[service] != null) return;
    final List<OnlineDictationModel> models;
    try {
      models = await ref.read(dictationModelsProvider(service).future);
    } catch (_) {
      // The settings say it.
      return;
    }
    if (!ref.mounted || state.models[service] != null) return;
    final model =
        models.where((m) => m.id == 'openai/whisper-large-v3').firstOrNull ??
        models.firstOrNull;
    if (model != null) choose(service, model);
  }

  void choose(OnlineDictationService service, OnlineDictationModel model) =>
      _set(state.copyWith(models: {...state.models, service: model}));

  void speak(String language) => _set(state.copyWith(language: language));

  void _set(DictationSettings settings) {
    state = settings;
    unawaited(
      ref
          .read(sharedPreferencesProvider)
          .setString(key, jsonEncode(settings.toJson())),
    );
  }
}

final dictationSettingsProvider =
    NotifierProvider<DictationSettingsNotifier, DictationSettings>(
      DictationSettingsNotifier.new,
    );

/// The models a service has for writing down speech, with their prices.
final dictationModelsProvider =
    FutureProvider.family<List<OnlineDictationModel>, OnlineDictationService>(
      (ref, service) => OnlineDictationModel.of(service),
      // The settings have a button for it.
      retry: (_, _) => null,
    );

/// Connects to a service; tests put one of their own in its place.
final onlineRecognizerProvider =
    Provider<
      SpeechRecognizer Function(
        OnlineDictationService service,
        OnlineDictationModel model, {
        required FutureOr<String> Function() apiKey,
        String? language,
      })
    >((ref) => OnlineRecognizer.new);

/// The model on the device.
const dictationModel = DictationModel.moonshineBase;

/// The downloaded model, shared by the device's accounts and left out of
/// backups: it can be downloaded again.
final dictationStoreProvider = FutureProvider<ModelStore>(
  (ref) async => ModelStore(
    Directory(
      p.join((await getApplicationSupportDirectory()).path, 'dictation'),
    ),
  ),
);

/// Whether the model is on the device, and how its download is doing.
class DictationFiles {
  const DictationFiles({this.missing, this.progress, this.error});

  /// How many bytes are still to be downloaded; null until that is known.
  final int? missing;

  /// How much of the download is done, from 0 to 1, while there is one.
  final double? progress;
  final String? error;

  bool get isReady => missing == 0;
}

/// Downloads the model, going on when the settings are closed.
class DictationFilesNotifier extends Notifier<DictationFiles> {
  @override
  DictationFiles build() {
    unawaited(_look());
    return const DictationFiles();
  }

  Future<ModelStore> get _store => ref.read(dictationStoreProvider.future);

  Future<void> _look({String? error}) async {
    DictationFiles found;
    try {
      found = DictationFiles(
        missing: await (await _store).bytesMissing(dictationModel),
        error: error,
      );
    } catch (e, st) {
      AppLogger().e(
        'Looking for the dictation model failed',
        error: e,
        stackTrace: st,
      );
      found = DictationFiles(error: error ?? '$e');
    }
    if (ref.mounted && state.progress == null) state = found;
  }

  Future<void> download() async {
    if (state.progress != null) return;
    final missing = state.missing;
    state = DictationFiles(missing: missing, progress: 0);
    BackgroundWork.instance.hold(this, 'Downloading the speech model');
    String? error;
    try {
      await for (final progress in (await _store).download(dictationModel)) {
        state = DictationFiles(missing: missing, progress: progress.fraction);
      }
    } on DownloadCancelled {
      // What came is kept for the next time.
    } catch (e, st) {
      AppLogger().e(
        'Downloading the dictation model failed',
        error: e,
        stackTrace: st,
      );
      error = 'The download stopped: $e. It goes on from here next time.';
    } finally {
      BackgroundWork.instance.release(this);
    }
    state = DictationFiles(missing: missing);
    await _look(error: error);
  }

  Future<void> cancel() async => (await _store).cancel(dictationModel);

  Future<void> delete() async {
    String? error;
    try {
      // Windows doesn't delete files that are in use.
      await ref.read(dictationProvider).unload();
      await (await _store).delete(dictationModel);
    } catch (e, st) {
      AppLogger().e(
        'Deleting the dictation model failed',
        error: e,
        stackTrace: st,
      );
      error = 'The speech model could not be deleted: $e';
    }
    await _look(error: error);
  }
}

final dictationFilesProvider =
    NotifierProvider<DictationFilesNotifier, DictationFiles>(
      DictationFilesNotifier.new,
    );

/// Whether the microphone buttons are there: in a beta build, once the model
/// is downloaded or the chosen service has a key.
final canDictateProvider = Provider<bool>((ref) {
  if (!dictationInBuild) return false;
  final settings = ref.watch(dictationSettingsProvider);
  return switch (settings.service) {
    null => ref.watch(dictationFilesProvider.select((files) => files.isReady)),
    final service =>
      settings.model != null &&
          (ref.watch(serviceKeyProvider(service.id)).value ?? '').isNotEmpty,
  };
});

/// The device's microphone.
final microphoneProvider = Provider<Microphone>((ref) => DeviceMicrophone());

/// Asks for a recording that goes on with the app out of view, when
/// [recordsUnseen] says so.
abstract interface class UnseenSpeaker {
  bool get recordsUnseen;
}

/// The app's one dictation, for whichever field or page is spoken to. With
/// the app out of view a recording ends, but for that of an [UnseenSpeaker].
final dictationProvider = Provider<Dictation>((ref) {
  final dictation = Dictation(
    microphone: ref.watch(microphoneProvider),
    open: () async {
      final settings = ref.read(dictationSettingsProvider);
      if (settings case DictationSettings(:final service?, :final model?)) {
        return ref.read(onlineRecognizerProvider)(
          service,
          model,
          apiKey: () async =>
              await ref
                  .read(settingsServiceProvider)
                  .getApiKeyFor(service.id) ??
              '',
          language: settings.languageCode,
        );
      }
      return SpeechRecognizer.open(
        dictationModel,
        await ref.read(dictationStoreProvider.future),
      );
    },
  );
  // The next recording goes to the one chosen then.
  ref.listen(
    dictationSettingsProvider,
    (_, _) => unawaited(dictation.unload()),
  );
  final lifecycle = AppLifecycleListener(
    onHide: () {
      final owner = dictation.owner;
      if (owner is UnseenSpeaker && owner.recordsUnseen) return;
      dictation.finish();
    },
  );
  ref.onDispose(() {
    lifecycle.dispose();
    dictation.dispose();
  });
  return dictation;
});
