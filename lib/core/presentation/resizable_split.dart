import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:material_ui/material_ui.dart';

/// Two sides with a line between them that the mouse can drag. The left
/// side keeps [leftWidth] until the line moves; while it does, only this
/// widget rebuilds, and [onResized] hears the final width once the button
/// is let go, so a saved width is written once per drag rather than on
/// every pointer move.
class ResizableSplit extends StatefulWidget {
  const ResizableSplit({
    super.key,
    required this.leftWidth,
    required this.minLeft,
    required this.minRight,
    required this.left,
    required this.right,
    required this.onResized,
    this.maxLeft = double.infinity,
    this.lineKey,
  });

  final double leftWidth;
  final double minLeft;
  final double maxLeft;

  /// What the right side keeps however far the line is dragged.
  final double minRight;
  final Widget left;
  final Widget right;
  final ValueChanged<double> onResized;
  final Key? lineKey;

  @override
  State<ResizableSplit> createState() => _ResizableSplitState();
}

class _ResizableSplitState extends State<ResizableSplit> {
  double? _dragged;
  double _startX = 0;
  double _startWidth = 0;

  double _clamp(double width, double room) {
    final max = (room - 1 - widget.minRight).clamp(0.0, widget.maxLeft);
    return width.clamp(widget.minLeft.clamp(0.0, max), max).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth;
        final width = _clamp(_dragged ?? widget.leftWidth, room);
        return Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: width,
                  child: RepaintBoundary(child: widget.left),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: RepaintBoundary(child: widget.right)),
              ],
            ),
            Positioned(
              key: widget.lineKey,
              left: width - 3,
              top: 0,
              bottom: 0,
              width: 7,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) {
                    _startX = event.position.dx;
                    _startWidth = width;
                    setState(() => _dragged = width);
                  },
                  onPointerMove: (event) {
                    if (_dragged == null) return;
                    if (event.buttons & kPrimaryButton == 0) return;
                    final next = _clamp(
                      _startWidth + event.position.dx - _startX,
                      room,
                    );
                    if (next != _dragged) setState(() => _dragged = next);
                  },
                  onPointerUp: (_) => _finish(),
                  onPointerCancel: (_) => _finish(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _finish() {
    final dragged = _dragged;
    if (dragged == null) return;
    setState(() => _dragged = null);
    if (dragged != widget.leftWidth) widget.onResized(dragged);
  }
}
