import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/material.dart';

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
        OutlineInputBorder(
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
      contentPadding: const EdgeInsets.fromLTRB(20, 14, 6, 14),
    );
  }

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
