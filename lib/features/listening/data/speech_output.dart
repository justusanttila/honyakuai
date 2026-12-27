import 'dart:async';

import 'package:local_speech/local_speech.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../services/app_logger.dart';
import '../../../services/background_work.dart';

/// Makes a text into speech and plays it.
abstract class SpeechOutput {
  /// Loads the voices, which takes a few seconds the first time.
  Future<void> open();

  /// The sentences of [text] as the device makes them.
  Stream<SpokenSentence> read(
    String text, {
    required String voice,
    required double speed,
  });

  /// Plays [sentences] to the end, or until [stop]. [onStart] is called as
  /// the voice gets to each.
  Future<void> play(
    Stream<SpokenSentence> sentences, {
    required void Function(SpokenSentence) onStart,
  });

  void pause();
  void resume();

  /// Stops at once. [play] returns when the sentence being made is done.
  Future<void> stop();

  /// How much is ready and not yet heard.
  Duration get ahead;

  /// How much of the current sentence has been heard, from 0 to 1.
  double get heard;

  /// Frees the memory the voices take. [open] loads them again.
  Future<void> close();
}

/// Kokoro's voices, run and played on the device.
///
/// While they play, the screen stays on, and Android keeps the app going
/// when the user turns it off.
class KokoroOutput implements SpeechOutput {
  KokoroOutput(this._store);

  final Future<ModelStore> Function() _store;
  final _player = SpeechPlayer();
  Future<SpeechEngine>? _engine;
  SpeechEngine? _opened;

  @override
  Future<void> open() async {
    final opening = _engine ??= _open();
    try {
      final engine = await opening;
      if (identical(_engine, opening)) _opened = engine;
    } catch (_) {
      if (identical(_engine, opening)) _engine = null;
      rethrow;
    }
  }

  Future<SpeechEngine> _open() async => SpeechEngine.open(
    SpeechModel.kokoro,
    await _store(),
    pronouncers: await EnglishPronouncer.loadAll(),
  );

  @override
  Stream<SpokenSentence> read(
    String text, {
    required String voice,
    required double speed,
  }) => SpeechReader(_opened!).read(text, voice: voice, speed: speed);

  @override
  Future<void> play(
    Stream<SpokenSentence> sentences, {
    required void Function(SpokenSentence) onStart,
  }) async {
    _keepGoing(true);
    try {
      await _player.play(sentences, onStart: onStart);
    } finally {
      _keepGoing(false);
    }
  }

  @override
  void pause() {
    _player.pause();
    _keepGoing(false);
  }

  @override
  void resume() {
    _player.resume();
    _keepGoing(true);
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Duration get ahead => _player.ahead;

  @override
  double get heard => _player.heard;

  @override
  Future<void> close() async {
    final engine = _engine;
    _engine = null;
    _opened = null;
    if (engine == null) return;
    try {
      await (await engine).close();
    } catch (e, st) {
      AppLogger().e('Closing the voices failed', error: e, stackTrace: st);
    }
  }

  void _keepGoing(bool on) {
    if (on) {
      BackgroundWork.instance.hold(this, 'Reading aloud');
    } else {
      BackgroundWork.instance.release(this);
    }
    unawaited(
      WakelockPlus.toggle(enable: on).catchError((Object e, StackTrace st) {
        AppLogger().e('Keeping the screen on failed', error: e, stackTrace: st);
      }),
    );
  }
}
