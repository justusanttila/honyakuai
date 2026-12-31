import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import 'listening_bar.dart';

/// The bars over the page, with the voice's among them. That one is dragged up
/// and down to where it covers nothing the reader wants to see, and gives way
/// to the others while they are shown. The page under them never moves.
class MovableBar extends StatefulWidget {
  const MovableBar({
    super.key,
    required this.place,
    required this.onMoved,
    this.systemBottom = 0,
    this.top,
    this.bottom,
    this.voiceBar,
    this.chip,
  });

  /// Where the voice's bar was last left: 0 at the bottom, 1 at the top.
  final double place;

  /// The bar was let go at a new place.
  final ValueChanged<double> onMoved;

  /// How much of the screen's bottom the system's own swipes start in. One
  /// from there goes home or brings up the navigation bar, and doesn't take
  /// the voice's bar along. Taps there still work.
  final double systemBottom;

  /// The bars at the edges of the screen, while they are shown.
  final Widget? top;
  final Widget? bottom;
  final Widget? voiceBar;

  /// What is said beside the voice's bar.
  final Widget? chip;

  @override
  State<MovableBar> createState() => _MovableBarState();
}

class _MovableBarState extends State<MovableBar> {
  final _barKey = GlobalKey();
  late double _place = widget.place;

  /// Where the bar would be if the finger could take it anywhere.
  double _wanted = 0;

  /// Whether the finger came down where the system's swipes start.
  bool _isSystems = false;

  @override
  void didUpdateWidget(MovableBar old) {
    super.didUpdateWidget(old);
    if (widget.place != old.place) _place = widget.place;
  }

  /// The highest and the lowest the top of the voice's bar goes. The phone's
  /// own bars come and go with the reader's, so they don't count here: the
  /// voice's would move with them wherever it is.
  ///
  /// At its lowest it lies above [systemBottom], but for the curve under the
  /// play button, so that it can be taken hold of all over.
  static ({double highest, double lowest}) _range(
    Size size,
    double systemBottom,
  ) {
    const highest = _edge;
    final under = math.max(_edge, systemBottom - ListeningBar.curveUnder);
    final lowest = size.height - under - ListeningBar.height;
    return (highest: highest, lowest: lowest < highest ? highest : lowest);
  }

  /// The room between the voice's bar and the edge of the screen.
  static const _edge = 8.0;

  void _drag(double delta) {
    _wanted += delta;
    final box = context.findRenderObject()! as RenderBox;
    final (:highest, :lowest) = _range(box.size, widget.systemBottom);
    if (lowest == highest) return;
    setState(
      () => _place = ((lowest - _wanted) / (lowest - highest)).clamp(0, 1),
    );
  }

  @override
  Widget build(BuildContext context) => CustomMultiChildLayout(
    delegate: _BarsLayout(
      _place,
      MediaQuery.paddingOf(context),
      widget.systemBottom,
    ),
    children: [
      if (widget.top case final top?) LayoutId(id: _Bar.top, child: top),
      if (widget.bottom case final bottom?)
        LayoutId(id: _Bar.bottom, child: bottom),
      if (widget.chip case final chip?) LayoutId(id: _Bar.chip, child: chip),
      if (widget.voiceBar case final voiceBar?)
        LayoutId(
          id: _Bar.voice,
          child: GestureDetector(
            key: _barKey,
            // The bar stays under the finger from where it came down.
            dragStartBehavior: DragStartBehavior.down,
            onVerticalDragDown: (details) {
              final box = context.findRenderObject()! as RenderBox;
              final at = box.globalToLocal(details.globalPosition).dy;
              _isSystems = at > box.size.height - widget.systemBottom;
            },
            onVerticalDragStart: (_) {
              if (_isSystems) return;
              // From where it is: the other bars may have moved it.
              final bar = _barKey.currentContext!.findRenderObject()!;
              _wanted = (bar as RenderBox)
                  .localToGlobal(
                    Offset.zero,
                    ancestor: context.findRenderObject(),
                  )
                  .dy;
            },
            onVerticalDragUpdate: (details) {
              if (!_isSystems) _drag(details.delta.dy);
            },
            onVerticalDragEnd: (_) {
              if (!_isSystems) widget.onMoved(_place);
            },
            // A button held down would show its name and keep the finger, and
            // the bar couldn't be dragged by it. A mouse over it still
            // shows the name.
            child: TooltipTheme(
              data: TooltipTheme.of(
                context,
              ).copyWith(triggerMode: TooltipTriggerMode.manual),
              child: voiceBar,
            ),
          ),
        ),
    ],
  );
}

enum _Bar { top, bottom, voice, chip }

class _BarsLayout extends MultiChildLayoutDelegate {
  _BarsLayout(this.place, this.padding, this.systemBottom);

  final double place;
  final EdgeInsets padding;
  final double systemBottom;

  static const _gap = 4.0;

  @override
  void performLayout(Size size) {
    final wide = BoxConstraints.tightFor(
      width: size.width,
    ).copyWith(maxHeight: size.height);
    var free = padding.top;
    if (hasChild(_Bar.top)) {
      free = layoutChild(_Bar.top, wide).height;
      positionChild(_Bar.top, Offset.zero);
    }
    var end = size.height - padding.bottom;
    if (hasChild(_Bar.bottom)) {
      end = size.height - layoutChild(_Bar.bottom, wide).height;
      positionChild(_Bar.bottom, Offset(0, end));
    }
    if (!hasChild(_Bar.voice)) return;

    final loose = BoxConstraints(maxWidth: size.width - 24);
    double left(Size child) => (size.width - child.width) / 2;
    final bar = layoutChild(_Bar.voice, loose);
    final (:highest, :lowest) = _MovableBarState._range(size, systemBottom);
    var top = lowest - place * (lowest - highest);
    final under = math.max(free + _gap, padding.top + _MovableBarState._edge);
    final over = math.min(
      end - _gap,
      size.height - padding.bottom - _MovableBarState._edge,
    );
    if (top > over - bar.height) top = over - bar.height;
    if (top < under) top = under;
    positionChild(_Bar.voice, Offset(left(bar), top));
    if (!hasChild(_Bar.chip)) return;

    final chip = layoutChild(_Bar.chip, loose);
    final above = top - _gap - chip.height;
    positionChild(
      _Bar.chip,
      Offset(left(chip), above < free ? top + bar.height + _gap : above),
    );
  }

  @override
  bool shouldRelayout(_BarsLayout old) =>
      place != old.place ||
      padding != old.padding ||
      systemBottom != old.systemBottom;
}
