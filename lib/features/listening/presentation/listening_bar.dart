import 'package:material_ui/material_ui.dart';

import '../../reader/presentation/reader_settings.dart';
import '../domain/book_listening.dart';

/// The voice's buttons, over the page buttons in the reader's bar.
class ListeningBar extends StatelessWidget {
  const ListeningBar({
    super.key,
    required this.listening,
    required this.colors,
    required this.onToggle,
    required this.onPrevious,
    required this.onNext,
    required this.onSettings,
    this.onBackToVoice,
  });

  final BookListening listening;
  final ReaderColors colors;
  final VoidCallback onToggle;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onSettings;

  /// Goes to the page the voice is on; null while it is the one shown.
  final VoidCallback? onBackToVoice;

  @override
  Widget build(BuildContext context) {
    final preparing = listening.status == ListeningStatus.preparing;
    final paused = listening.status == ListeningStatus.paused;
    Widget button(String tooltip, IconData icon, VoidCallback? onPressed) =>
        IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          icon: Icon(icon),
          color: colors.muted,
          disabledColor: colors.muted.withValues(alpha: 0.3),
          onPressed: onPressed,
        );
    final style = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: colors.muted);
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          button('Previous sentence', Icons.fast_rewind, onPrevious),
          if (preparing)
            SizedBox(
              width: 40,
              child: Center(
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: colors.muted,
                  ),
                ),
              ),
            )
          else
            button(
              paused ? 'Go on reading aloud' : 'Pause',
              paused ? Icons.play_arrow : Icons.pause,
              onToggle,
            ),
          button('Next sentence', Icons.fast_forward, onNext),
          Expanded(
            child: Center(
              child: onBackToVoice != null
                  ? TextButton(
                      onPressed: onBackToVoice,
                      style: TextButton.styleFrom(foregroundColor: colors.text),
                      child: const Text(
                        'Back to the voice',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    )
                  : preparing
                  ? Text('Getting the voice ready…', style: style, maxLines: 1)
                  : ValueListenableBuilder(
                      valueListenable: listening.ahead,
                      builder: (context, ahead, _) =>
                          _Ahead(ahead, style: style),
                    ),
            ),
          ),
          button('Voice and speed', Icons.tune, onSettings),
          button('Stop reading aloud', Icons.close, listening.stop),
        ],
      ),
    );
  }
}

/// How much speech is ready ahead of the voice. When it runs out the voice
/// has to wait, which this shows coming, by shape as well as colour.
class _Ahead extends StatelessWidget {
  const _Ahead(this.seconds, {this.style});

  final int? seconds;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final seconds = this.seconds;
    // All of it is ready: nothing can run out.
    if (seconds == null) return const SizedBox.shrink();
    final (icon, color) = seconds >= 20
        ? (Icons.check_circle_outline, const Color(0xFF4CAF50))
        : seconds >= 5
        ? (Icons.timelapse, const Color(0xFFF5A623))
        : (Icons.warning_amber, const Color(0xFFE5533D));
    return Tooltip(
      message: 'Speech ready ahead of the voice',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              '$seconds s ready',
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
