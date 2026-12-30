import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:speech_input/speech_input.dart';

import '../../services/app_logger.dart';
import '../../services/background_work.dart';
import 'dictation_beta.dart';

/// The model that writes down speech.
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
/// is downloaded.
final canDictateProvider = Provider<bool>(
  (ref) =>
      dictationInBuild &&
      ref.watch(dictationFilesProvider.select((files) => files.isReady)),
);

/// The app's one dictation, for whichever field or page is spoken to. With
/// the app out of view the microphone hears nothing, so a recording ends
/// there.
final dictationProvider = Provider<Dictation>((ref) {
  final dictation = Dictation(
    open: () async => SpeechRecognizer.open(
      dictationModel,
      await ref.read(dictationStoreProvider.future),
    ),
  );
  final lifecycle = AppLifecycleListener(onHide: dictation.finish);
  ref.onDispose(() {
    lifecycle.dispose();
    dictation.dispose();
  });
  return dictation;
});
