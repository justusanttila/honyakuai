import 'dart:async';
import 'dart:typed_data';

import 'package:honyakuai/features/listening/data/speech_output.dart';
import 'package:local_speech/local_speech.dart';

/// A voice without sound: each sentence is there at once, and the voice gets
/// to the next one when the test says so.
class FakeSpeech implements SpeechOutput {
  final log = <String>[];
  final _waiting = <SpokenSentence>[];
  final texts = <SpokenSentence, String>{};
  Completer<void>? _ended;
  void Function(SpokenSentence)? _onStart;
  bool _allMade = false;
  Object? openError;

  /// What the voice has said, a sentence at a time.
  final said = <String>[];

  @override
  double heard = 0;

  @override
  Duration ahead = const Duration(seconds: 30);

  @override
  Future<void> open() async {
    log.add('open');
    if (openError case final error?) throw error;
  }

  @override
  Stream<SpokenSentence> read(
    String text, {
    required String voice,
    required double speed,
  }) async* {
    log.add('read $voice $speed');
    for (final sentence in splitSentences(text)) {
      final made = SpokenSentence(
        start: sentence.start,
        end: sentence.end,
        audio: SpeechAudio(Float32List(24000), 24000),
        pauseAfter: Duration.zero,
        madeIn: const Duration(milliseconds: 500),
      );
      texts[made] = sentence.of(text);
      yield made;
    }
  }

  @override
  Future<void> play(
    Stream<SpokenSentence> sentences, {
    required void Function(SpokenSentence) onStart,
  }) async {
    final ended = _ended = Completer<void>();
    _onStart = onStart;
    _allMade = false;
    final making = sentences.listen(
      (sentence) {
        _waiting.add(sentence);
        if (_waiting.length == 1 && texts.isNotEmpty && !_begun) speakNext();
      },
      onError: (Object e) {
        if (!ended.isCompleted) ended.completeError(e);
      },
      onDone: () {
        _allMade = true;
        if (_waiting.isEmpty && !_begun && !ended.isCompleted) ended.complete();
      },
    );
    try {
      await ended.future;
    } finally {
      _waiting.clear();
      _begun = false;
      await making.cancel();
    }
  }

  bool _begun = false;

  /// The voice gets to the next sentence, or ends after the last one.
  void speakNext() {
    _begun = true;
    heard = 0;
    if (_waiting.isEmpty) {
      if (_allMade) _ended!.complete();
      return;
    }
    final sentence = _waiting.removeAt(0);
    said.add(texts[sentence]!);
    _onStart!(sentence);
  }

  @override
  void pause() => log.add('pause');

  @override
  void resume() => log.add('resume');

  @override
  Future<void> stop() async {
    log.add('stop');
    if (_ended case final ended? when !ended.isCompleted) ended.complete();
  }

  @override
  Future<void> close() async => log.add('close');
}
