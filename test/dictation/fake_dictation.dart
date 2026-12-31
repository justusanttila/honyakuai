import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:honyakuai/features/dictation/dictation_providers.dart';
import 'package:speech_input/speech_input.dart';

/// A microphone that hears a second of sound, and a model that writes down
/// what the test says was said.
class FakeDictation implements Microphone, SpeechRecognizer {
  String says = 'Who is that?';
  bool allowed = true;
  bool isOn = false;

  /// How loud the sound is, of 32768. A quiet room is louder than 0.
  int loudness = 900;

  /// Holds up the microphone until it is done.
  Completer<void>? starting;

  /// Holds up the writing until it is done.
  Completer<void>? writing;
  StreamController<Uint8List>? _sound;

  late final dictation = Dictation(microphone: this, open: () async => this);

  /// Speaks to this instead, with the model downloaded or not.
  List<Override> overrides({bool downloaded = true}) => [
    dictationFilesProvider.overrideWith(
      () => FakeDictationFiles(downloaded ? 0 : dictationModel.bytes),
    ),
    dictationProvider.overrideWithValue(dictation),
  ];

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<Stream<Uint8List>> start() async {
    await starting?.future;
    isOn = true;
    final sound = _sound = StreamController<Uint8List>();
    sound.add(
      Uint8List.sublistView(Int16List(16000)..fillRange(0, 16000, loudness)),
    );
    return sound.stream;
  }

  @override
  Future<void> stop() async {
    isOn = false;
    unawaited(_sound?.close());
    _sound = null;
  }

  /// Whether it writes down what was said so far at each pause.
  @override
  bool writesAlong = false;

  /// Says [text] so far, and rests.
  void sayAlong(String text) {
    says = text;
    _sound!.add(
      Uint8List.sublistView(Int16List(24000)..fillRange(0, 16000, 9000)),
    );
  }

  @override
  Future<String> write(Float32List samples) async {
    await writing?.future;
    return says;
  }

  @override
  Future<void> close() async {}
}

class FakeDictationFiles extends DictationFilesNotifier {
  FakeDictationFiles(this.missing);

  final int missing;

  @override
  DictationFiles build() => DictationFiles(missing: missing);

  @override
  Future<void> download() async =>
      state = DictationFiles(missing: missing, progress: 0.25);

  void arrive() => state = const DictationFiles(missing: 0);

  @override
  Future<void> delete() async =>
      state = DictationFiles(missing: dictationModel.bytes);
}
