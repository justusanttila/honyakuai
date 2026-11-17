import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/providers/settings_provider.dart';

/// The narrowest window that offers a second pane beside the tabs.
const sidePaneMinWidth = 1200.0;

/// The main views, in tab order.
const mainViewNames = ['Translate', 'Review', 'Assistant'];

const _prefsKey = 'side_pane_view';

/// The view shown in the second pane on wide windows (an index into
/// [mainViewNames]), or null when the pane is closed. Remembered between
/// runs.
final sidePaneViewProvider = StateNotifierProvider<SidePaneView, int?>(
  (ref) => SidePaneView(ref),
);

class SidePaneView extends StateNotifier<int?> {
  SidePaneView(this._ref) : super(_load(_ref));

  final Ref _ref;

  static int? _load(Ref ref) {
    try {
      final saved = ref.read(sharedPreferencesProvider).getInt(_prefsKey);
      if (saved == null || saved < 0 || saved >= mainViewNames.length) {
        return null;
      }
      return saved;
    } catch (_) {
      return null;
    }
  }

  void show(int? view) {
    state = view;
    try {
      final prefs = _ref.read(sharedPreferencesProvider);
      if (view == null) {
        prefs.remove(_prefsKey);
      } else {
        prefs.setInt(_prefsKey, view);
      }
    } catch (_) {}
  }

  /// Opens the pane on a view [currentTab] doesn't show, or closes it.
  /// Translate opens beside Review; anything else opens beside the
  /// assistant, which is meant for editing what Review shows.
  void toggle(int currentTab) {
    if (state != null) {
      show(null);
    } else {
      show(switch (currentTab) {
        0 => 1,
        1 => 2,
        _ => 1,
      });
    }
  }
}

/// A second view beside the tabs, with its own switch between them.
class SidePane extends ConsumerWidget {
  const SidePane({super.key, required this.view, required this.views});

  /// The view shown, an index into [views].
  final int view;

  /// One widget per entry of [mainViewNames].
  final List<Widget> views;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pane = ref.read(sidePaneViewProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      for (var i = 0; i < mainViewNames.length; i++)
                        ButtonSegment(value: i, label: Text(mainViewNames[i])),
                    ],
                    selected: {view},
                    onSelectionChanged: (s) => pane.show(s.first),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'Close side pane',
                onPressed: () => pane.show(null),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: KeyedSubtree(key: ValueKey(view), child: views[view]),
        ),
      ],
    );
  }
}
