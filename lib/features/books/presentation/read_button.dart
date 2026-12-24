import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../reader/presentation/reader_providers.dart';
import 'book_navigation.dart';

/// Start or Continue reading, on the book page and the library's card.
/// When the book takes a moment to open, it says so with a spinner and
/// takes no taps until the reader is there.
class ReadButton extends ConsumerWidget {
  const ReadButton({
    super.key,
    required this.bookId,
    required this.onPressed,
    this.style,
    this.iconSize = 24,
  });

  final String bookId;

  /// Null while the book has nothing to read.
  final VoidCallback? onPressed;
  final ButtonStyle? style;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final position = ref.watch(readerPositionProvider(bookId));
    final opening = ref.watch(openingReaderProvider);
    final here = opening == bookId;
    return FilledButton.icon(
      style: style,
      onPressed: opening == null ? onPressed : null,
      icon: here
          ? SizedBox.square(
              dimension: iconSize,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : Icon(Icons.chrome_reader_mode_outlined, size: iconSize),
      label: Text(
        here
            ? 'Opening…'
            : position == null
            ? 'Start reading'
            : 'Continue reading',
      ),
    );
  }
}
