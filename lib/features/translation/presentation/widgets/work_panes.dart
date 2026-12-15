import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart';

import '../../../../core/providers/settings_provider.dart';
import '../../../../services/app_logger.dart';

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
    } catch (e) {
      // A layout preference: without it the work area opens as it does at
      // first launch.
      AppLogger().d('Could not read the open panes', error: e);
    }
    return const [0];
  }

  void _set(List<int> views) {
    state = views;
    try {
      _ref
          .read(sharedPreferencesProvider)
          .setString(_prefsKey, views.join(','));
    } catch (e) {
      AppLogger().d('Could not save the open panes', error: e);
    }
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

  /// What a tap on [view]'s tab does: opens it beside the [shown] views,
  /// or closes it if it is on screen and not the last.
  void toggle(int view, List<int> shown, double width) {
    if (!shown.contains(view)) {
      open(view, width);
    } else if (shown.length > 1) {
      close(view);
    }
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
            onTap: () => panes.toggle(i, shown, width),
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

/// How wide each view would like to be beside the others, in
/// [mainViewNames] order: a share of the room rather than pixels, set by
/// dragging the lines between them. Remembered between runs.
final paneWeightsProvider = StateNotifierProvider<PaneWeights, List<double>>(
  (ref) => PaneWeights(ref),
);

class PaneWeights extends StateNotifier<List<double>> {
  PaneWeights(this._ref) : super(_load(_ref));

  final Ref _ref;
  static const _key = 'pane_widths';

  static List<double> _load(Ref ref) {
    try {
      final saved = ref.read(sharedPreferencesProvider).getString(_key);
      final parts = [
        for (final part in (saved ?? '').split(',')) ?double.tryParse(part),
      ];
      if (parts.length == mainViewNames.length && parts.every((w) => w > 0)) {
        return parts;
      }
    } catch (e) {
      AppLogger().d('Could not read the pane widths', error: e);
    }
    return paneMinWidths;
  }

  void set(List<double> weights) {
    state = weights;
    try {
      _ref
          .read(sharedPreferencesProvider)
          .setString(_key, weights.map((w) => w.toStringAsFixed(1)).join(','));
    } catch (e) {
      AppLogger().d('Could not save the pane widths', error: e);
    }
  }
}

/// The widths [shown] views get out of [room]: shared by [weights], but
/// never under a view's minimum while the room allows it.
List<double> paneWidths(List<int> shown, List<double> weights, double room) {
  final total = shown.fold<double>(0, (sum, v) => sum + weights[v]);
  final widths = [for (final v in shown) room * weights[v] / total];
  final minimum = shown.fold<double>(0, (sum, v) => sum + paneMinWidths[v]);
  if (minimum > room) return widths;
  // Views under their minimum get it; the others give up the difference in
  // proportion to what they have above theirs.
  for (var round = 0; round < shown.length; round++) {
    var lacking = 0.0;
    var spare = 0.0;
    for (var i = 0; i < shown.length; i++) {
      final min = paneMinWidths[shown[i]];
      if (widths[i] < min) {
        lacking += min - widths[i];
        widths[i] = min;
      } else {
        spare += widths[i] - min;
      }
    }
    if (lacking == 0 || spare == 0) break;
    for (var i = 0; i < shown.length; i++) {
      final over = widths[i] - paneMinWidths[shown[i]];
      if (over > 0) widths[i] -= lacking * over / spare;
    }
  }
  return widths;
}

/// The views on screen side by side. The lines between them can be
/// dragged, as Slugger's side panels: a thin handle that follows the
/// pointer directly (no gesture to win first) and saves once let go. Each
/// view keeps its place (and state) as others open and close around it,
/// and paints on its own, so dragging a line repaints only what moves.
class WorkPanes extends ConsumerStatefulWidget {
  const WorkPanes({super.key, required this.shown, required this.views});

  /// The views on screen, in tab order.
  final List<int> shown;

  /// One widget per entry of [mainViewNames].
  final List<Widget> views;

  @override
  ConsumerState<WorkPanes> createState() => _WorkPanesState();
}

class _WorkPanesState extends ConsumerState<WorkPanes> {
  /// The weights while a line is dragged; saved when it is let go.
  List<double>? _dragged;
  double _dragStartX = 0;
  List<double> _dragStartWidths = const [];

  void _start(int line, double x, List<double> widths) {
    _dragStartX = x;
    _dragStartWidths = widths;
    _move(line, x);
  }

  void _move(int line, double x) {
    final shown = widget.shown;
    final widths = [..._dragStartWidths];
    final pair = widths[line] + widths[line + 1];
    final leftMin = paneMinWidths[shown[line]];
    final rightMin = paneMinWidths[shown[line + 1]];
    if (pair < leftMin + rightMin) return;
    final left = (widths[line] + x - _dragStartX)
        .clamp(leftMin, pair - rightMin)
        .toDouble();
    widths[line] = left;
    widths[line + 1] = pair - left;
    final List<double> saved = ref.read(paneWeightsProvider);
    final weights = [...(_dragged ?? saved)];
    for (var i = 0; i < shown.length; i++) {
      weights[shown[i]] = widths[i];
    }
    setState(() => _dragged = weights);
  }

  void _end() {
    final dragged = _dragged;
    if (dragged == null) return;
    ref.read(paneWeightsProvider.notifier).set(dragged);
    setState(() => _dragged = null);
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.shown;
    final List<double> saved = ref.watch(paneWeightsProvider);
    final weights = _dragged ?? saved;
    return LayoutBuilder(
      builder: (context, constraints) {
        final widths = paneWidths(
          shown,
          weights,
          constraints.maxWidth - (shown.length - 1),
        );
        final handles = <Widget>[];
        var x = 0.0;
        for (var i = 0; i < shown.length - 1; i++) {
          x += widths[i];
          handles.add(
            Positioned(
              key: ValueKey('pane-line-$i'),
              left: x - 3,
              top: 0,
              bottom: 0,
              width: 7,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) =>
                      _start(i, event.position.dx, widths),
                  onPointerMove: (event) {
                    if (event.buttons & kPrimaryButton != 0) {
                      _move(i, event.position.dx);
                    }
                  },
                  onPointerUp: (_) => _end(),
                  onPointerCancel: (_) => _end(),
                ),
              ),
            ),
          );
          x += 1;
        }
        return Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0)
                    VerticalDivider(
                      key: ValueKey('pane-divider-${shown[i]}'),
                      width: 1,
                    ),
                  SizedBox(
                    key: ValueKey('pane-${shown[i]}'),
                    width: widths[i],
                    child: RepaintBoundary(child: widget.views[shown[i]]),
                  ),
                ],
              ],
            ),
            ...handles,
          ],
        );
      },
    );
  }
}
