import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/providers/settings_provider.dart';

/// The narrowest window that shows the book screen's views side by side
/// instead of as tabs.
const workPanesMinWidth = 1000.0;

/// Whether a window of this size shows the views side by side.
bool showsWorkPanes(Size size) => size.width >= workPanesMinWidth;

/// The main views, in tab order.
const mainViewNames = ['Translate', 'Review', 'Assistant'];

/// How narrow each view can get beside another, in [mainViewNames] order.
const paneMinWidths = [600.0, 560.0, 400.0];

const _prefsKey = 'open_panes';

/// Which of the open views (oldest first) fit beside each other in
/// [width], in tab order. The newest always shows; older ones give way
/// when there is no room for them.
List<int> fittingPanes(List<int> open, double width) {
  final shown = <int>[];
  var used = 0.0;
  for (final view in open.reversed) {
    final need = paneMinWidths[view] + (shown.isEmpty ? 0 : 1);
    if (shown.isEmpty || used + need <= width) {
      shown.add(view);
      used += need;
    }
  }
  return shown..sort();
}

/// The views open side by side on wide windows (indexes into
/// [mainViewNames]), oldest first; never empty. Remembered between runs.
final openPanesProvider = StateNotifierProvider<OpenPanes, List<int>>(
  (ref) => OpenPanes(ref),
);

class OpenPanes extends StateNotifier<List<int>> {
  OpenPanes(this._ref) : super(_load(_ref));

  final Ref _ref;

  static List<int> _load(Ref ref) {
    try {
      final saved = ref.read(sharedPreferencesProvider).getString(_prefsKey);
      final views = [
        for (final part in (saved ?? '').split(',')) ?int.tryParse(part.trim()),
      ].where((v) => v >= 0 && v < mainViewNames.length).toSet().toList();
      if (views.isNotEmpty) return views;
    } catch (_) {}
    return const [0];
  }

  void _set(List<int> views) {
    state = views;
    try {
      _ref
          .read(sharedPreferencesProvider)
          .setString(_prefsKey, views.join(','));
    } catch (_) {}
  }

  /// Opens [view] beside the others, or brings it back if it had given way.
  /// Views that no longer fit [width] beside it close.
  void open(int view, double width) {
    final next = [...state.where((v) => v != view), view];
    final fit = fittingPanes(next, width);
    _set(next.where(fit.contains).toList());
  }

  /// Opens [view] if [width] doesn't show it already.
  void reveal(int view, double width) {
    if (!fittingPanes(state, width).contains(view)) open(view, width);
  }

  /// Closes [view], unless it is the only one open.
  void close(int view) {
    final next = state.where((v) => v != view).toList();
    if (next.isNotEmpty) _set(next);
  }
}

/// The views as toggles in the top bar of a wide window: a view not on
/// screen opens beside the others, one on screen closes (unless it is the
/// last). Views that no longer fit close to make room.
class WorkPaneTabs extends ConsumerWidget {
  const WorkPaneTabs({super.key, required this.shown, required this.width});

  /// The views on screen.
  final List<int> shown;

  /// The width the views share.
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final panes = ref.read(openPanesProvider.notifier);
    final indicator =
        theme.tabBarTheme.indicatorColor ?? theme.colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < mainViewNames.length; i++)
          _PaneTab(
            key: Key('pane-tab-$i'),
            label: mainViewNames[i],
            on: shown.contains(i),
            indicator: indicator,
            tooltip: !shown.contains(i)
                ? 'Open ${mainViewNames[i]} beside'
                : shown.length > 1
                ? 'Close ${mainViewNames[i]}'
                : null,
            onTap: () {
              if (!shown.contains(i)) {
                panes.open(i, width);
              } else if (shown.length > 1) {
                panes.close(i);
              }
            },
          ),
      ],
    );
  }
}

class _PaneTab extends StatelessWidget {
  const _PaneTab({
    super.key,
    required this.label,
    required this.on,
    required this.indicator,
    required this.onTap,
    this.tooltip,
  });

  final String label;
  final bool on;
  final Color indicator;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tab = InkWell(
      onTap: onTap,
      customBorder: const RoundedRectangleBorder(),
      child: Container(
        height: 48,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: on ? indicator : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            color: on
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
    return Semantics(
      selected: on,
      button: true,
      child: tooltip == null ? tab : Tooltip(message: tooltip!, child: tab),
    );
  }
}

/// The views on screen side by side, divided by thin lines. Each keeps
/// its place (and state) as others open and close around it.
class WorkPanes extends StatelessWidget {
  const WorkPanes({super.key, required this.shown, required this.views});

  /// The views on screen, in tab order.
  final List<int> shown;

  /// One widget per entry of [mainViewNames].
  final List<Widget> views;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final view in shown) ...[
          if (view != shown.first)
            VerticalDivider(key: ValueKey('pane-divider-$view'), width: 1),
          Expanded(
            key: ValueKey('pane-$view'),
            flex: paneMinWidths[view].round(),
            child: views[view],
          ),
        ],
      ],
    );
  }
}
