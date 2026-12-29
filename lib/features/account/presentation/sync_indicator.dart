import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../account_providers.dart';
import '../domain/library_sync.dart';

/// The top bar's [title] with the [LibrarySyncIndicator] beside it, whose
/// words show where the title leaves room for them.
class SyncTitle extends StatelessWidget {
  const SyncTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
        LibrarySyncIndicator(
          room:
              constraints.maxWidth -
              _widthOf(context, title, DefaultTextStyle.of(context).style),
        ),
      ],
    ),
  );
}

double _widthOf(BuildContext context, String text, TextStyle? style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// That the library is syncing, once that takes longer than a moment, and
/// that the cloud can't be reached. Otherwise nothing shows, so the short
/// rounds every few minutes don't blink.
class LibrarySyncIndicator extends ConsumerWidget {
  const LibrarySyncIndicator({super.key, this.room = 0});

  /// How wide it may be to have words beside its icon; without room for
  /// them the icon stands alone.
  final double room;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(librarySyncProvider).value;
    if (sync == null) return const SizedBox.shrink();
    return SyncIndicator(key: ObjectKey(sync), sync: sync, room: room);
  }
}

/// The indicator for [sync] as it stands.
class SyncIndicator extends StatefulWidget {
  const SyncIndicator({super.key, required this.sync, this.room = 0});

  final LibrarySync sync;
  final double room;

  /// How long a round runs before it shows.
  static const showAfter = Duration(seconds: 1);

  @override
  State<SyncIndicator> createState() => _SyncIndicatorState();
}

class _SyncIndicatorState extends State<SyncIndicator> {
  Timer? _delay;
  bool _long = false;

  @override
  void initState() {
    super.initState();
    widget.sync.addListener(_changed);
    _follow();
  }

  @override
  void dispose() {
    widget.sync.removeListener(_changed);
    _delay?.cancel();
    super.dispose();
  }

  void _changed() => setState(_follow);

  void _follow() {
    if (!widget.sync.working) {
      _delay?.cancel();
      _delay = null;
      _long = false;
    } else {
      _delay ??= Timer(
        SyncIndicator.showAfter,
        () => setState(() => _long = true),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final offline =
        widget.sync.account != null &&
        widget.sync.status == LibrarySyncStatus.offline;
    if (!_long && !offline) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final text = _long ? 'Syncing…' : 'Offline';
    final icon = _long
        ? SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: color),
          )
        : Icon(Icons.cloud_off_outlined, size: 16, color: color);
    final style = theme.textTheme.labelMedium?.copyWith(color: color);
    return Tooltip(
      message: _long
          ? 'Syncing your library'
          : 'Offline: your library syncs when the connection is back',
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            // The padding, the icon and the gap take 34.
            if (widget.room >= _widthOf(context, text, style) + 35) ...[
              const SizedBox(width: 6),
              Text(text, style: style, maxLines: 1),
            ],
          ],
        ),
      ),
    );
  }
}
