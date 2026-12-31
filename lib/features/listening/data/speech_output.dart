import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:read_aloud/read_aloud.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../services/app_logger.dart';
import '../domain/listening_settings.dart';
import 'phone_player.dart' show PhonePlayer;

/// Makes a text into speech and plays it.
abstract class SpeechOutput {
  /// Gets the voice of [settings] ready, which takes a few seconds the first
  /// time when it is on the device. It says the words in [spellings] as they
  /// are written there.
  Future<void> open(
    ListeningSettings settings, {
    Map<String, String> spellings = const {},
  });

  /// The sentences of [text] from [from] on as they are made, in the voice
  /// last opened, or with [lower] in one a little deeper.
  Stream<SpokenSentence> read(
    String text,
    ListeningSettings settings, {
    int from = 0,
    bool lower = false,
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

  /// How much of the current sentence has been heard, from 0 to 1.
  double get heard;

  /// Frees the memory the device's voices take, but keeps what they read
  /// lately. [open] loads them again.
  Future<void> unload();

  /// Frees all the memory this takes. [open] loads the voices again.
  Future<void> close();
}

/// The voices of a model on the device, Phonon or another, or of a service.
///
/// The last ten minutes or so stay in memory, whichever voice read them:
/// going back is immediate, and a service isn't paid for them twice.
///
/// While a voice plays, the screen stays on. When the user turns it off, the
/// player on Android keeps the app going ([PhonePlayer]).
class VoiceOutput implements SpeechOutput {
  VoiceOutput({
    required Future<ModelStore> Function() store,
    required this.apiKey,
    this.connect = OnlineSpeech.new,
    @visibleForTesting this.openEngine,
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

  /// Tests put a voice of their own in the device's place.
  final Future<SpeechEngine> Function(SpeechModel model)? openEngine;

  final _player = SpeechPlayer();
  final _memory = SpeechMemory();

  /// The voices on the device, and what asks them for one sentence at a time.
  /// That stays the same for as long as they are loaded: after a skip, the
  /// sentence left behind is still being made when the next one is wanted.
  Future<({SpeechEngine engine, SpeechMaker maker})>? _engine;

  /// The model that [_engine] is, or will be, loaded from.
  SpeechModel? _loaded;
  OnlineSpeech? _online;
  SpeechReader? _reader;

  @override
  Future<void> open(
    ListeningSettings settings, {
    Map<String, String> spellings = const {},
  }) async {
    final service = settings.service;
    final device = settings.device;
    final joined = service != null || device.joinsSyllables;
    SpeechMaker spelled(SpeechMaker maker) =>
        RespellingMaker(maker, Respellings(spellings, joined: joined));
    if (service == null) {
      _online?.close();
      _online = null;
      // Two of them at once may be more than a phone has memory for.
      final closing = _engine != null && _loaded?.id != device.id
          ? _closeEngine()
          : null;
      _loaded = device;
      final opening = _engine ??= _open(device, after: closing);
      try {
        final (engine: _, :maker) = await opening;
        // Closed again meanwhile.
        if (!identical(_engine, opening)) return;
        _reader = SpeechReader(spelled(maker));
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
      spelled(_memory.over(online, name: '${service.id}/${model.id}')),
      atOnce: 3,
    );
  }

  Future<({SpeechEngine engine, SpeechMaker maker})> _open(
    SpeechModel model, {
    Future<void>? after,
  }) async {
    await after;
    final engine =
        await (openEngine?.call(model) ??
            SpeechEngine.open(model, await _store()));
    return (
      engine: engine,
      maker: _memory.over(engine, name: engine.model.id, oneAtATime: true),
    );
  }

  @override
  Stream<SpokenSentence> read(
    String text,
    ListeningSettings settings, {
    int from = 0,
    bool lower = false,
  }) {
    final sentences = _reader!.read(
      text,
      voice: settings.service == null
          ? settings.voice
          : settings.onlineVoice!.voice.id,
      speed: settings.speed,
      from: from,
    );
    return lower ? sentences.map(_lowered) : sentences;
  }

  /// How much lower: enough to tell it from the story, and still the same
  /// voice.
  static const _lower = 0.94;

  /// Played that much slower, the same audio is that much lower.
  static SpokenSentence _lowered(SpokenSentence sentence) => SpokenSentence(
    start: sentence.start,
    end: sentence.end,
    audio: SpeechAudio(
      sentence.audio.samples,
      (sentence.audio.sampleRate * _lower).round(),
    ),
    pauseAfter: sentence.pauseAfter,
    madeIn: sentence.madeIn,
  );

  @override
  Future<void> play(
    Stream<SpokenSentence> sentences, {
    required void Function(SpokenSentence) onStart,
  }) async {
    _keepScreenOn(true);
    try {
      await _player.play(sentences, onStart: onStart, waitsForMaking: false);
    } finally {
      _keepScreenOn(false);
    }
  }

  @override
  void pause() {
    _player.pause();
    _keepScreenOn(false);
  }

  @override
  void resume() {
    _player.resume();
    _keepScreenOn(true);
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  double get heard => _player.heard;

  @override
  Future<void> unload() => _closeEngine();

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
      final opened = (await engine).engine;
      // Not from under the sentence it is making.
      await _memory.settle();
      await opened.close();
    } catch (e, st) {
      AppLogger().e('Closing the voices failed', error: e, stackTrace: st);
    }
  }

  void _keepScreenOn(bool on) => unawaited(
    WakelockPlus.toggle(enable: on).catchError((Object e, StackTrace st) {
      AppLogger().e('Keeping the screen on failed', error: e, stackTrace: st);
    }),
  );
}
