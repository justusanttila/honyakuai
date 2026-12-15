import 'package:material_ui/material_ui.dart';

/// Chat messages are written in the body text size of the app (16), not the
/// smaller default of Markdown and plain text (14).
abstract final class ChatText {
  static TextStyle? of(BuildContext context) =>
      Theme.of(context).textTheme.bodyLarge;

  /// Gives [child] (a Markdown view, say) the chat text size by making its
  /// default body text the larger one.
  static Widget sized(BuildContext context, Widget child) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.copyWith(
          bodyMedium: theme.textTheme.bodyLarge,
        ),
      ),
      child: DefaultTextStyle.merge(style: of(context), child: child),
    );
  }
}
