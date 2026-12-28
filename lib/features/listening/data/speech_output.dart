import 'dart:async';

import 'package:read_aloud/read_aloud.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../services/app_logger.dart';
import '../../../services/background_work.dart';
import '../domain/listening_settings.dart';

/// Makes a text into speech and plays it.
abstract class SpeechOutput {
  /// Gets the voice of [settings] ready, which takes a few seconds the first
  /// time when it is on the device.
  Future<void> open(ListeningSettings settings);

  /// How words sound that the app has learned; the voices follow it as it
  /// changes.
  WordReadings get readings;

  /// The words of [text] the voice last opened can only guess, or none for a
  /// service, which reads in its own way.
  Future<List<UnknownWord>> unknownWords(String text);

  /// How a word sounds that the user wrote as [respelling], in the voice's
  /// symbols; null when nothing in it can be said.
  Future<String?> soundOf(String respelling);

  /// The sentences of [text] from [from] on as they are made, in the voice
  /// last opened.
  Stream<SpokenSentence> read(
    String text,
    ListeningSettings settings, {
    int from = 0,
  });

  /// Plays [sentences] to the end, or until [stop]. [onStart] is called as
  /// the voice gets to each.
  Future<void> play(
    Stream<SpokenSentence> sentences, {
    required void Function(SpokenSentence) onStart,
  });

  void pause();
  void resume();

  /// Stops at once. What is being made then is kept for the next [read].
  Future<void> stop();

  /// How much is ready and not yet heard.
  Duration get ahead;

  /// How much of the current sentence has been heard, from 0 to 1.
  double get heard;

  /// Frees the memory the voices take. [open] loads them again.
  Future<void> close();
}

/// Kokoro's voices, run on the device, or those of a service.
///
/// The last ten minutes or so stay in memory, whichever voice read them:
/// going back is immediate, and a service isn't paid for them twice.
///
/// While a voice plays, the screen stays on, and Android keeps the app going
/// when the user turns it off.
class VoiceOutput implements SpeechOutput {
  VoiceOutput({
    required Future<ModelStore> Function() store,
    required this.apiKey,
    this.connect = OnlineSpeech.new,
  }) : _store = store;

  final Future<ModelStore> Function() _store;

  /// The user's key for a service, or null without one.
  final Future<String?> Function(OnlineSpeechService service) apiKey;

  /// Tests connect to a service of their own.
  final OnlineSpeech Function(
    OnlineSpeechService service,
    OnlineSpeechModel model, {
    required String apiKey,
  })
  connect;

  @override
  final readings = WordReadings();
  Future<Map<EnglishAccent, EnglishPronouncer>>? _loading;

  Future<Map<EnglishAccent, EnglishPronouncer>> get _pronouncers =>
      _loading ??= EnglishPronouncer.loadAll(readings: readings);

  @override
  Future<List<UnknownWord>> unknownWords(String text) async => _online != null
      ? const []
      : unknownWordsIn(text, (await _pronouncers)[EnglishAccent.american]!);

  @override
  Future<String?> soundOf(String respelling) async => readingOfRespelling(
    respelling,
    (await _pronouncers)[EnglishAccent.american]!,
  );

  final _player = SpeechPlayer();
  final _memory = SpeechMemory();
  Future<SpeechEngine>? _engine;
  OnlineSpeech? _online;
  SpeechReader? _reader;

  @override
  Future<void> open(ListeningSettings settings) async {
    final service = settings.service;
    if (service == null) {
      _online?.close();
      _online = null;
      final opening = _engine ??= _open();
      try {
        final engine = await opening;
        // Closed again meanwhile.
        if (!identical(_engine, opening)) return;
        _reader = SpeechReader(
          _memory.over(engine, name: engine.model.id, oneAtATime: true),
        );
      } catch (_) {
        if (identical(_engine, opening)) _engine = null;
        rethrow;
      }
      return;
    }
    final model = settings.onlineVoice?.model;
    final key = await apiKey(service) ?? '';
    if (model == null || key.isEmpty) {
      throw OnlineSpeechError(
        'Choose a voice and enter an API key for ${service.label} first.',
      );
    }
    // The device's own voices take a few hundred megabytes.
    unawaited(_closeEngine());
    var online = _online;
    if (online == null ||
        online.service != service ||
        online.model.id != model.id ||
        online.apiKey != key) {
      online?.close();
      online = _online = connect(service, model, apiKey: key);
    }
    _reader = SpeechReader(
      _memory.over(online, name: '${service.id}/${model.id}'),
      atOnce: 3,
    );
  }

  Future<SpeechEngine> _open() async => SpeechEngine.open(
    SpeechModel.kokoro,
    await _store(),
    pronouncers: await _pronouncers,
  );

  @override
  Stream<SpokenSentence> read(
    String text,
    ListeningSettings settings, {
    int from = 0,
  }) => _reader!.read(
    text,
    voice: settings.service == null
        ? settings.voice
        : settings.onlineVoice!.voice.id,
    speed: settings.speed,
    crowd: settings.crowd,
    from: from,
  );

  @override
  Future<void> play(
    Stream<SpokenSentence> sentences, {
    required void Function(SpokenSentence) onStart,
  }) async {
    _keepGoing(true);
    try {
      await _player.play(sentences, onStart: onStart, waitsForMaking: false);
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
    _online?.close();
    _online = null;
    await _closeEngine();
    _memory.clear();
  }

  Future<void> _closeEngine() async {
    final engine = _engine;
    _engine = null;
    if (engine == null) return;
    try {
      final opened = await engine;
      // Not from under the sentence it is making.
      await _memory.settle();
      await opened.close();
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
