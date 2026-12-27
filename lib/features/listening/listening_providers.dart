import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_speech/local_speech.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/providers/settings_provider.dart';
import '../../services/app_logger.dart';
import '../../services/background_work.dart';
import 'data/speech_output.dart';
import 'domain/listening_settings.dart';

/// The voice and speed, the same for every book. Kept on the device: another
/// may need a slower speed to keep up.
class ListeningSettingsNotifier extends Notifier<ListeningSettings> {
  static const key = 'listening_settings';

  @override
  ListeningSettings build() {
    final raw = ref.watch(sharedPreferencesProvider).getString(key);
    if (raw == null) return usualListening;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final voice = json['voice'];
      final speed = json['speed'];
      return (
        voice: SpeechModel.kokoro.voices.any((v) => v.id == voice)
            ? voice as String
            : usualListening.voice,
        speed: speed is num
            ? speed.toDouble().clamp(minListeningSpeed, maxListeningSpeed)
            : usualListening.speed,
      );
    } catch (_) {
      return usualListening;
    }
  }

  void update({String? voice, double? speed}) {
    state = (voice: voice ?? state.voice, speed: speed ?? state.speed);
    unawaited(
      ref
          .read(sharedPreferencesProvider)
          .setString(
            key,
            jsonEncode({'voice': state.voice, 'speed': state.speed}),
          ),
    );
  }
}

final listeningSettingsProvider =
    NotifierProvider<ListeningSettingsNotifier, ListeningSettings>(
      ListeningSettingsNotifier.new,
    );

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
      () => KokoroOutput(() => ref.read(voiceStoreProvider.future)),
);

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
    return const VoiceFiles();
  }

  Future<ModelStore> get _store => ref.read(voiceStoreProvider.future);

  /// Looks at what is on the disk.
  Future<VoiceFiles> look({String? error}) async {
    VoiceFiles found;
    try {
      final missing = await (await _store).bytesMissing(SpeechModel.kokoro);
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
      await for (final progress in (await _store).download(
        SpeechModel.kokoro,
      )) {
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

  Future<void> cancel() async => (await _store).cancel(SpeechModel.kokoro);

  Future<void> delete() async {
    String? error;
    try {
      await (await _store).delete(SpeechModel.kokoro);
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
