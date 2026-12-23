import 'package:flutter/widgets.dart';

/// Keeps the end of a conversation in view when its room shrinks, as when
/// the keyboard opens: the text moves up with it, as in the Assistant's
/// chat. Someone reading further up stays where they are, and text added at
/// the end doesn't move the view.
class KeepEndScrollController extends ScrollController {
  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _KeepEndPosition(
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
  );
}

class _KeepEndPosition extends ScrollPositionWithSingleContext {
  _KeepEndPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
  });

  /// How far from the end still counts as being there.
  static const _nearEnd = 48.0;

  /// How much height went away in this layout, while at the end.
  double _lost = 0;

  @override
  bool applyViewportDimension(double viewportDimension) {
    _lost =
        hasPixels &&
            hasContentDimensions &&
            hasViewportDimension &&
            pixels >= maxScrollExtent - _nearEnd
        ? this.viewportDimension - viewportDimension
        : 0;
    return super.applyViewportDimension(viewportDimension);
  }

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    // Moved within the layout, so no frame draws the end covered.
    if (_lost > 0 && maxScrollExtent > pixels) {
      correctPixels((pixels + _lost).clamp(minScrollExtent, maxScrollExtent));
    }
    _lost = 0;
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}
