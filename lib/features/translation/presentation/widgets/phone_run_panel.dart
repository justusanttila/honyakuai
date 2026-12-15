import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The run panel pinned under a phone's chapter list: cost, progress, the
/// queue line and the buttons.
///
/// It takes the height its content needs, as long as the chapter list
/// above keeps [listRoom] (or half of [availableHeight] on very short
/// screens); only past that does it scroll. Before, it stopped at half the
/// height, so a web novel download bar over the screen was enough to make
/// a running translation's panel scroll.
class PhoneRunPanel extends StatelessWidget {
  const PhoneRunPanel({
    super.key,
    required this.availableHeight,
    required this.children,
  });

  /// Height of the whole Translate tab.
  final double availableHeight;
  final List<Widget> children;

  /// Room the chapter list keeps above the panel.
  static const listRoom = 180.0;

  static double maxHeightFor(double availableHeight) =>
      math.max(availableHeight * 0.5, availableHeight - listRoom);

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const Key('phone-run-panel'),
      elevation: 8,
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeightFor(availableHeight)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}
