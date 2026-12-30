import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../dictation/presentation/dictate_button.dart';

/// The chat composers' look, taken from ChapterAI's prompt field: a filled
/// pill-shaped field with the send or stop button inside it at the trailing
/// end, centred on the field.
///
/// Pass both to a [ChatComposerConfig] together with
/// `submitInsideField: true`.
abstract final class ChatComposerStyle {
  static const _radius = 25.0;

  static InputDecoration decoration(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        (_windows ? _PaddedOutlineBorder.new : OutlineInputBorder.new)(
          borderRadius: BorderRadius.circular(_radius),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      // Dimmer than the default hint, so it reads as a placeholder and not
      // as typed text (ChapterAI uses 54 % of the text colour).
      hintStyle: TextStyle(color: scheme.onSurface.withValues(alpha: 0.4)),
      border: border(scheme.outlineVariant),
      enabledBorder: border(scheme.outlineVariant),
      disabledBorder: border(scheme.outlineVariant.withValues(alpha: 0.5)),
      focusedBorder: border(scheme.onSurface, 1.5),
      contentPadding: EdgeInsets.fromLTRB(20, 14, 6, _windows ? 18 : 14),
    );
  }

  /// The padding of the smaller outlined fields that also write to the AI.
  /// Give them `isDense: true` and [TextAlignVertical.top] too: an outlined
  /// field that centres its text ignores the padding.
  static EdgeInsets get densePadding => _windows
      ? const EdgeInsets.fromLTRB(12, 10, 12, 14)
      : const EdgeInsets.all(12);

  /// Segoe UI, the Windows font, has more room above its letters than below,
  /// so a line centred by its box looks too low. The fields lift it by 2.
  static bool get _windows => defaultTargetPlatform == TargetPlatform.windows;

  /// [action] with a microphone before it that writes in [controller], where
  /// the app can take dictation. It goes while the model answers.
  static ComposerActionBuilder actionFor(TextEditingController controller) =>
      (context, action) => WithDictation(
        controller: controller,
        builder: (context, microphone) {
          final button = ChatComposerStyle.action(context, action);
          if (microphone == null) return button;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (action.kind != ComposerActionKind.stop) microphone,
              button,
            ],
          );
        },
      );

  /// Send is a faded paper plane; stop is a small square inside a spinning
  /// ring, so the button also shows that the model is working.
  static Widget action(BuildContext context, ComposerAction action) {
    final color = Theme.of(context).colorScheme.onSurface;
    const size = BoxConstraints.tightFor(width: 48, height: 48);
    if (action.kind == ComposerActionKind.stop) {
      return IconButton(
        onPressed: action.onPressed,
        tooltip: action.tooltip,
        constraints: size,
        padding: EdgeInsets.zero,
        icon: SizedBox.square(
          dimension: 28,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox.square(
                dimension: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
              Icon(Icons.stop, size: 16, color: color),
            ],
          ),
        ),
      );
    }
    return Opacity(
      opacity: action.onPressed == null ? 0.35 : 0.7,
      child: IconButton(
        onPressed: action.onPressed,
        tooltip: action.tooltip,
        constraints: size,
        padding: EdgeInsets.zero,
        icon: Icon(
          action.kind == ComposerActionKind.saveEdit ? Icons.check : Icons.send,
          color: color,
        ),
      ),
    );
  }
}

/// An outline around a field without a label, whose text goes where the
/// padding puts it. Flutter centres the text of other outlined fields
/// whatever their padding, and the composer has no setting for that.
class _PaddedOutlineBorder extends OutlineInputBorder {
  const _PaddedOutlineBorder({super.borderSide, super.borderRadius});

  @override
  bool get isOutline => false;

  @override
  _PaddedOutlineBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => _PaddedOutlineBorder(
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
  );
}
