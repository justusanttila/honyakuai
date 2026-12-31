import 'dart:async';

import 'package:flutter/foundation.dart' show ValueChanged, ValueListenable;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_input/speech_input.dart';

import '../../../core/presentation/app_snack_bar.dart';
import '../../../services/app_logger.dart';
import '../dictation_beta.dart';
import '../dictation_providers.dart';
import 'voice_waveform.dart';

/// Records for [owner] and gives back what was said. Null when there is
/// nothing to go on with, which the user is told unless they cancelled it.
/// [onFailed] is told it too, for a user who may not be looking.
Future<String?> dictate(
  Dictation dictation,
  Object owner,
  Snacks snacks, {
  ValueChanged<String>? onFailed,
}) async {
  String? failed(void Function(String) show, String message) {
    show(message);
    onFailed?.call(message);
    return null;
  }

  try {
    final text = await dictation.record(owner);
    if (text != '') return text;
    final heard = dictation.heard;
    AppLogger().w('No words in what was recorded: $heard');
    return heard != null && heard.isSilent
        ? failed(
            snacks.warning,
            'The microphone gave no sound. Another app may be using it, or it '
            'is switched off.',
          )
        : failed(
            snacks.info,
            'No words could be made out. Try again closer to the microphone.',
          );
  } on MicrophoneDenied {
    return failed(
      snacks.warning,
      'To speak, allow HonyakuAI to use the microphone in the device’s '
      'settings.',
    );
  } on PlatformException catch (e, st) {
    AppLogger().e('The microphone failed', error: e, stackTrace: st);
    return failed(
      snacks.error,
      'The microphone could not be used: ${e.message ?? e.code}',
    );
  } on OnlineDictationError catch (e, st) {
    AppLogger().e('Dictation failed', error: e, stackTrace: st);
    return failed(snacks.error, '$e');
  } catch (e, st) {
    AppLogger().e('Dictation failed', error: e, stackTrace: st);
    return failed(snacks.error, 'What you said could not be written down: $e');
  }
}

/// The text of a field where it matters whether it was spoken: what is asked
/// aloud is answered aloud while the book is listened to.
class SpokenTextController extends TextEditingController {
  /// Whether any of the text was spoken. Emptied, the field starts afresh.
  bool get hasSpoken => _hasSpoken;
  bool _hasSpoken = false;

  @override
  set value(TextEditingValue newValue) {
    if (newValue.text.isEmpty) _hasSpoken = false;
    super.value = newValue;
  }
}

/// Puts [text] where the cursor is in [controller], or in place of the
/// selected words, with a space to the words around it.
void insertSpoken(TextEditingController controller, String text) =>
    _putSpoken(controller, controller.value, text);

/// Makes the field what it was at [value] with [text] put in there.
void _putSpoken(
  TextEditingController controller,
  TextEditingValue value,
  String text,
) {
  final at = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: value.text.length);
  final before = at.textBefore(value.text);
  final after = at.textAfter(value.text);
  final spoken = [
    if (before.isNotEmpty && !RegExp(r'[\s“‘"(\[]$').hasMatch(before)) ' ',
    text,
    if (RegExp(r'^[\p{L}\p{N}“‘(\[]', unicode: true).hasMatch(after)) ' ',
  ].join();
  controller.value = TextEditingValue(
    text: '$before$spoken$after',
    selection: TextSelection.collapsed(offset: before.length + spoken.length),
  );
  if (controller is SpokenTextController) controller._hasSpoken = true;
}

/// Gives a text field the button that writes in it what is said, or null
/// while the app can't do that.
class WithDictation extends StatelessWidget {
  const WithDictation({
    super.key,
    required this.controller,
    required this.builder,
  });

  final TextEditingController controller;
  final Widget Function(BuildContext context, Widget? button) builder;

  @override
  Widget build(BuildContext context) => !dictationInBuild
      ? builder(context, null)
      : Consumer(
          builder: (context, ref, _) => builder(
            context,
            ref.watch(canDictateProvider)
                ? DictateButton(controller: controller)
                : null,
          ),
        );
}

/// Records on the first tap. What is said comes into the field at each pause,
/// where the device writes it down, and the whole on the second tap, to be
/// looked over before it is sent or saved.
class DictateButton extends ConsumerStatefulWidget {
  const DictateButton({super.key, required this.controller});

  final TextEditingController controller;

  @override
  ConsumerState<DictateButton> createState() => _DictateButtonState();
}

class _DictateButtonState extends ConsumerState<DictateButton> {
  late final Dictation _dictation = ref.read(dictationProvider);

  @override
  void dispose() {
    final dictation = _dictation;
    // The button of another field may be listening, and can't be told while
    // the tree is taken down.
    unawaited(Future.microtask(() => dictation.cancelFor(this)));
    super.dispose();
  }

  Future<void> _press() async {
    if (identical(_dictation.owner, this)) return _dictation.finish();
    final controller = widget.controller;
    // The field before the first words came, and with the latest of them.
    TextEditingValue? before;
    String? shown;
    var puts = false;
    void put(String text) {
      puts = true;
      _putSpoken(controller, before ??= controller.value, text);
      shown = controller.text;
      puts = false;
    }

    void draft() {
      final text = _dictation.draft.value;
      if (!mounted || text.isEmpty) return;
      if (identical(_dictation.owner, this)) put(text);
    }

    // Whoever types in the words, or sends them, is done speaking: the next
    // ones would undo that.
    void edited() {
      if (puts || shown == null || controller.text == shown) return;
      _dictation.cancelFor(this);
    }

    _dictation.draft.addListener(draft);
    controller.addListener(edited);
    try {
      final text = await dictate(_dictation, this, Snacks.of(context));
      if (text != null && mounted) put(text);
    } finally {
      _dictation.draft.removeListener(draft);
      controller.removeListener(edited);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _dictation,
    builder: (context, _) {
      final status = identical(_dictation.owner, this)
          ? _dictation.status
          : DictationStatus.idle;
      final color = Theme.of(
        context,
      ).colorScheme.onSurface.withValues(alpha: 0.7);
      final button = IconButton(
        key: const Key('dictate'),
        tooltip: dictationTooltip(status),
        constraints: const BoxConstraints.tightFor(width: 44, height: 48),
        padding: EdgeInsets.zero,
        onPressed: status == DictationStatus.writing ? null : _press,
        icon: DictationIcon(
          status: status,
          level: _dictation.level,
          color: color,
        ),
      );
      if (status != DictationStatus.recording) return button;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 6),
          VoiceWaveform(level: _dictation.level, color: color, width: 45),
          button,
        ],
      );
    },
  );
}

String dictationTooltip(DictationStatus status) => switch (status) {
  DictationStatus.idle => 'Speak',
  DictationStatus.starting => 'Starting the microphone…',
  DictationStatus.recording => 'Done speaking',
  DictationStatus.writing => 'Writing it down…',
};

/// A microphone, with a ring around it until it can hear: a Bluetooth headset
/// takes a second or two. It turns into a red stop button that swells with the
/// voice it hears, and then into a ring while the text is made.
class DictationIcon extends StatelessWidget {
  const DictationIcon({
    super.key,
    required this.status,
    required this.level,
    required this.color,
  });

  final DictationStatus status;
  final ValueListenable<double> level;
  final Color color;

  static const _red = Color(0xFFE5533D);

  @override
  Widget build(BuildContext context) => switch (status) {
    DictationStatus.idle => Icon(Icons.mic_none, color: color),
    DictationStatus.starting => SizedBox.square(
      dimension: 30,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CircularProgressIndicator(strokeWidth: 2, color: color),
          ),
          Icon(Icons.mic, size: 18, color: color),
        ],
      ),
    ),
    DictationStatus.recording => SizedBox.square(
      dimension: 40,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ValueListenableBuilder(
            valueListenable: level,
            builder: (_, level, _) => AnimatedContainer(
              duration: const Duration(milliseconds: 100),
              width: 26 + 14 * level,
              height: 26 + 14 * level,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _red.withValues(alpha: 0.25),
              ),
            ),
          ),
          const Icon(Icons.stop, color: _red),
        ],
      ),
    ),
    DictationStatus.writing => SizedBox.square(
      dimension: 20,
      child: CircularProgressIndicator(strokeWidth: 2, color: color),
    ),
  };
}
