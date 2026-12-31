import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:speech_input/speech_input.dart';

import '../../../services/app_logger.dart';
import '../../dictation/domain/edit_answer.dart';
import '../domain/book_listening.dart';

/// Asks someone listening to the book about a small change the AI proposes:
/// the voice reads it, a chime sounds, and they say "approve it" or "reject it", or
/// press their headphones once or twice.
///
/// Whatever else is heard changes nothing. The voice asks once more, and then
/// leaves the change for the screen.
class EditsAloud extends ChangeNotifier {
  EditsAloud({
    required this.voice,
    required this.dictation,
    required this.canHear,
    required this.onAwaitsAnswer,
  }) {
    dictation.addListener(_dictationChanged);
  }

  final BookListening voice;
  final Dictation dictation;

  /// Whether the microphone hears right now. With the screen off it may not.
  final bool Function() canHear;

  /// The AI goes on after a change was rejected, and the voice will read what
  /// it says.
  final VoidCallback onAwaitsAnswer;

  /// What the voice reads in between ([BookListening.aside]) when it says
  /// what became of a change.
  static const said = #edits;

  static const waits = 'The change waits on the screen.';
  static const _again = 'Say “approve it” or “reject it”.';

  /// How long nothing is said before it stops listening, and how long the
  /// speaker rests when they are done.
  static const _patience = Duration(seconds: 8);
  static const _longest = Duration(seconds: 20);
  static const _rest = Duration(milliseconds: 1200);

  /// The chime may come into the microphone.
  static const _chime = Duration(milliseconds: 700);
  static const _tick = Duration(milliseconds: 100);

  _Asked? _asked;

  /// Whether the change was read and its answer is waited for.
  bool get isOpen => _asked?.isOpen ?? false;

  /// Whether the answer is being heard right now, for the screen to show.
  bool get isListening =>
      _asked != null &&
      identical(dictation.owner, _asked) &&
      dictation.status == DictationStatus.recording;

  /// Whether what is recorded is an answer to a change.
  bool get isRecording => _asked != null && identical(dictation.owner, _asked);

  void _dictationChanged() {
    if (_asked != null) notifyListeners();
  }

  /// Reads [text], which tells of the change and asks about it, and gives back
  /// the answer. Null when there is none: the change then waits on the screen.
  Future<EditAnswer?> ask(String text) async {
    giveUp();
    final asked = _asked = _Asked();
    try {
      if (!await voice.readAside(asked, text)) return null;
      for (var again = false; ; again = true) {
        if (asked.isOver || !dictation.isIdle || !canHear()) break;
        asked.isOpen = true;
        notifyListeners();
        final heard = await _listen(asked);
        asked.isOpen = false;
        if (asked.isOver) return asked.pressed;
        if (heard == null) break;
        final answer = EditAnswer.of(heard);
        if (answer != null) return answer;
        if (again) break;
        if (!await voice.readAside(asked, _again)) return null;
      }
      if (!asked.isOver) tell(waits);
      return null;
    } finally {
      asked.isOpen = false;
      if (identical(_asked, asked)) _asked = null;
      if (!_disposed) notifyListeners();
    }
  }

  /// What was said, or null when the microphone or the model failed.
  Future<String?> _listen(_Asked asked) async {
    var floor = 1.0;
    var peak = 0.0;
    var quiet = Duration.zero;
    var ticks = 0;
    final timer = Timer.periodic(_tick, (_) {
      if (!isListening) return;
      final now = _tick * ++ticks;
      final level = dictation.level.value;
      floor = min(floor, level);
      if (now > _chime) peak = max(peak, level);
      // Measured against the room, which in a car is loud.
      final speaks = level > floor + max(0.12, (peak - floor) * 0.35);
      quiet = speaks ? Duration.zero : quiet + _tick;
      final draft = dictation.draft.value;
      final spoke = draft.isNotEmpty || peak - floor > 0.2;
      if ((EditAnswer.of(draft)?.approves ?? false) ||
          (spoke && quiet >= _rest) ||
          (!spoke && now >= _patience) ||
          now >= _longest) {
        dictation.finish();
      }
    });
    // Each new draft means that they rested only now.
    void drafted() => quiet = Duration.zero;
    dictation.draft.addListener(drafted);
    try {
      return await dictation.record(asked);
    } catch (e, st) {
      AppLogger().e('The answer was not heard', error: e, stackTrace: st);
      return null;
    } finally {
      timer.cancel();
      dictation.draft.removeListener(drafted);
    }
  }

  /// The headphones were pressed, which answers for the reader.
  void press(EditAnswer answer) {
    if (!isOpen) return;
    _asked!.pressed = answer;
    giveUp();
  }

  /// A headset ended the recording itself. That can also be a phone call, so
  /// it only counts what was said.
  void endRecording() => dictation.finish();

  /// Leaves the change for the screen, without a word.
  void giveUp() {
    final asked = _asked;
    if (asked == null) return;
    asked.isOver = true;
    dictation.cancelFor(asked);
  }

  /// Says [text] in a moment when nothing else is read.
  void tell(String text) {
    if (!voice.isOn || (voice.isGoing && !voice.givesWay)) return;
    unawaited(voice.readAside(said, text, givesWay: true));
  }

  bool _disposed = false;

  @override
  void dispose() {
    // What listens to it can't be told while the tree is taken down.
    unawaited(Future.microtask(giveUp));
    _disposed = true;
    dictation.removeListener(_dictationChanged);
    super.dispose();
  }
}

class _Asked {
  bool isOpen = false;
  bool isOver = false;
  EditAnswer? pressed;
}
