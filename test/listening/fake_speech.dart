import 'dart:async';
import 'dart:typed_data';

import 'package:honyakuai/features/listening/data/speech_output.dart';
import 'package:honyakuai/features/listening/domain/listening_settings.dart';
import 'package:read_aloud/read_aloud.dart';

/// A voice without sound: each sentence is there at once, and the voice gets
/// to the next one when the test says so.
class FakeSpeech implements SpeechOutput {
  @override
  final readings = WordReadings();

  /// What it can only guess, where a text has them.
  List<String> strange = [];

  @override
  Future<List<UnknownWord>> unknownWords(String text) async => [
    for (final word in strange)
      if (text.contains(word)) UnknownWord(word, 'With $word.'),
  ];

  @override
  Future<String?> soundOf(String respelling) async => 'ˈA$respelling';

  final log = <String>[];
  final _waiting = <SpokenSentence>[];
  final texts = <SpokenSentence, String>{};
  Completer<void>? _ended;
  void Function(SpokenSentence)? _onStart;
  bool _allMade = false;
  Object? openError;
  Duration madeIn = const Duration(milliseconds: 500);

  /// How long each sentence takes.
  int seconds = 1;

  /// Whether the sentences of a paragraph are read as one.
  bool together = false;

  /// What the voice has said, a sentence at a time.
  final said = <String>[];

  @override
  double heard = 0;

  @override
  Duration ahead = const Duration(seconds: 30);

  @override
  Future<void> open(ListeningSettings settings) async {
    log.add('open');
    if (openError case final error?) throw error;
  }

  @override
  Stream<SpokenSentence> read(
    String text,
    ListeningSettings settings, {
    int from = 0,
  }) async* {
    final voice = settings.service == null
        ? settings.voice
        : settings.onlineVoice!.voice.id;
    log.add('read $voice ${settings.speed}');
    final sentences = [
      for (final sentence in splitSentences(text.substring(from)))
        TextSentence(
          from + sentence.start,
          from + sentence.end,
          endsParagraph: sentence.endsParagraph,
        ),
    ];
    for (var i = 0; i < sentences.length; i++) {
      var sentence = sentences[i];
      final start = sentence.start;
      while (together && !sentence.endsParagraph && i + 1 < sentences.length) {
        sentence = sentences[++i];
      }
      final made = SpokenSentence(
        start: start,
        end: sentence.end,
        audio: SpeechAudio(Float32List(24000 * seconds), 24000),
        pauseAfter: Duration.zero,
        madeIn: madeIn,
      );
      texts[made] = text.substring(start, sentence.end);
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
