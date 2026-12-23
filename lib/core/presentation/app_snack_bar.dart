import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../navigation/top_page.dart';
import 'app_theme.dart';

/// What a snack bar tells the user, which sets its colour and icon.
enum SnackKind { info, success, warning, error }

/// The app's snack bars: a rounded card that slides in from the top, coloured
/// by its [SnackKind], like ChapterAI's. Tap or swipe it up to close it.
///
/// Take the handle before any `await`, the same way as a
/// `ScaffoldMessenger`, then show messages on it later:
///
/// ```dart
/// final snacks = Snacks.of(context);
/// await work();
/// snacks.success('Saved');
/// ```
class Snacks {
  Snacks._(this._overlay, this._theme);

  /// The handle for [context]'s app. The card takes [context]'s theme, so
  /// it matches pages with their own theme, such as the reader.
  factory Snacks.of(BuildContext context) => Snacks._(
    Overlay.maybeOf(context, rootOverlay: true) ??
        appNavigatorKey.currentState?.overlay,
    Theme.of(context),
  );

  final OverlayState? _overlay;
  final ThemeData _theme;

  /// The card on screen; a new one replaces it.
  static _SnackEntry? _current;

  void info(
    String message, {
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => show(
    message,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  void success(
    String message, {
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => show(
    message,
    kind: SnackKind.success,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  void warning(
    String message, {
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => show(
    message,
    kind: SnackKind.warning,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  void error(
    String message, {
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) => show(
    message,
    kind: SnackKind.error,
    duration: duration,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  /// Shows [message] in place of any snack bar already up. It closes by
  /// itself after [duration]: longer for warnings, errors and ones with an
  /// action, so there is time to read or press it. With [atBottom] it comes
  /// in from the bottom, where it leaves the first lines of a page free.
  void show(
    String message, {
    SnackKind kind = SnackKind.info,
    bool atBottom = false,
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final overlay = _overlay;
    if (overlay == null || !overlay.mounted) return;
    _current?.remove();
    final hasAction = actionLabel != null && onAction != null;
    final entry = _SnackEntry();
    entry.overlayEntry = OverlayEntry(
      builder: (context) => Theme(
        data: _theme,
        child: _SnackOverlay(
          key: ObjectKey(entry),
          message: message,
          kind: kind,
          atBottom: atBottom,
          duration: duration ?? _defaultDuration(kind, hasAction),
          actionLabel: hasAction ? actionLabel : null,
          onAction: hasAction ? onAction : null,
          onGone: entry.remove,
        ),
      ),
    );
    _current = entry;
    overlay.insert(entry.overlayEntry!);
  }

  static Duration _defaultDuration(SnackKind kind, bool hasAction) {
    if (hasAction) return const Duration(seconds: 6);
    return switch (kind) {
      SnackKind.info || SnackKind.success => const Duration(seconds: 3),
      SnackKind.warning || SnackKind.error => const Duration(seconds: 5),
    };
  }

  /// Takes down the snack bar on screen, if any.
  static void hide() => _current?.remove();
}

class _SnackEntry {
  OverlayEntry? overlayEntry;

  void remove() {
    if (Snacks._current == this) Snacks._current = null;
    final entry = overlayEntry;
    overlayEntry = null;
    if (entry != null && entry.mounted) entry.remove();
  }
}

/// Colours and icon of one [SnackKind] on a light or dark theme.
@visibleForTesting
class SnackColors {
  const SnackColors(this.background, this.foreground, this.icon);

  final Color background;
  final Color foreground;
  final IconData icon;

  static SnackColors of(SnackKind kind, ThemeData theme) {
    var scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    // Pages like the reader only change the brightness; follow it.
    if (scheme.brightness != theme.brightness) {
      scheme = AppTheme.scheme(theme.brightness);
    }
    return switch (kind) {
      SnackKind.info => SnackColors(
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        Icons.info_outline_rounded,
      ),
      SnackKind.success => SnackColors(
        dark ? const Color(0xFF1B3322) : Colors.green.shade50,
        dark ? Colors.green.shade200 : Colors.green.shade900,
        Icons.check_circle_outline_rounded,
      ),
      SnackKind.warning => SnackColors(
        dark ? const Color(0xFF3A2B12) : Colors.orange.shade50,
        dark ? Colors.orange.shade200 : Colors.orange.shade900,
        Icons.warning_amber_rounded,
      ),
      // The dark scheme's error container is a loud red; keep it as calm
      // as the other dark cards.
      SnackKind.error => SnackColors(
        dark ? const Color(0xFF3D1A1C) : scheme.errorContainer,
        dark ? const Color(0xFFFFB4AB) : scheme.onErrorContainer,
        Icons.error_outline_rounded,
      ),
    };
  }
}

/// The card itself, without the sliding in and out.
class SnackCard extends StatelessWidget {
  const SnackCard({
    super.key,
    required this.message,
    this.kind = SnackKind.info,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final SnackKind kind;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = SnackColors.of(kind, theme);
    final dark = theme.brightness == Brightness.dark;
    return Container(
      constraints: const BoxConstraints(maxWidth: 600, minWidth: 200),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.foreground.withValues(alpha: dark ? 0.3 : 0.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.45 : 0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(colors.icon, color: colors.foreground, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: colors.foreground,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 1.4,
                  ),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    foregroundColor: colors.foreground,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: theme.textTheme.labelLarge?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SnackOverlay extends StatefulWidget {
  const _SnackOverlay({
    super.key,
    required this.message,
    required this.kind,
    required this.atBottom,
    required this.duration,
    required this.actionLabel,
    required this.onAction,
    required this.onGone,
  });

  final String message;
  final SnackKind kind;
  final bool atBottom;
  final Duration duration;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onGone;

  @override
  State<_SnackOverlay> createState() => _SnackOverlayState();
}

class _SnackOverlayState extends State<_SnackOverlay>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );
  late final _slide = Tween(
    begin: Offset(0, widget.atBottom ? 1 : -1),
    end: Offset.zero,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
  late final _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );
  Timer? _timer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _timer = Timer(widget.duration, _close);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    await _controller.reverse();
    if (mounted) widget.onGone();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final atBottom = widget.atBottom;
    return Positioned(
      top: atBottom ? null : padding.top + 8,
      bottom: atBottom ? padding.bottom + 8 : null,
      left: 0,
      right: 0,
      child: SlideTransition(
        position: _slide,
        child: FadeTransition(
          opacity: _fade,
          child: Center(
            child: Dismissible(
              key: const ValueKey('app-snack-bar'),
              direction: atBottom ? DismissDirection.down : DismissDirection.up,
              onDismissed: (_) => widget.onGone(),
              child: GestureDetector(
                onTap: _close,
                child: Semantics(
                  liveRegion: true,
                  child: SnackCard(
                    message: widget.message,
                    kind: widget.kind,
                    actionLabel: widget.actionLabel,
                    onAction: widget.onAction == null
                        ? null
                        : () {
                            _close();
                            widget.onAction!();
                          },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
