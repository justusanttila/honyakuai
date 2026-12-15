import 'package:material_ui/material_ui.dart';

/// The app's [ScrollBehavior], taken from Slugger: identical to [MaterialScrollBehavior] except
/// that Windows gets the same trackpad-tuned fling physics Flutter already
/// gives macOS.
///
/// Flutter's default leaves Windows on [ClampingScrollPhysics], tuned for
/// touch flicks. A Windows trackpad reports a swipe's momentum as a handful
/// of large, uneven position jumps rather than one smooth stream (see
/// flutter/flutter#114082), and clamping physics decelerates that motion so
/// hard it reads as the scroll abruptly stopping mid-swipe. Bouncing physics
/// with the fast deceleration rate — what macOS already uses — absorbs those
/// jumps into a smooth decay instead, which is why every scrollable in the
/// app (library, chapter list, Review, chats) benefits from switching it here rather
/// than on each list individually.
class AppScrollBehavior extends MaterialScrollBehavior {
  static const _trackpadPhysics = _TrackpadBouncingPhysics(
    decelerationRate: ScrollDecelerationRate.fast,
    parent: RangeMaintainingScrollPhysics(),
  );

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    if (getPlatform(context) == TargetPlatform.windows) {
      return _trackpadPhysics;
    }
    return super.getScrollPhysics(context);
  }
}

/// [BouncingScrollPhysics] with a shorter rubber-band stretch than stock
/// Flutter, in both ways content can go past the edge:
///
///  * A fling that carries past the edge overshoots along a spring (see
///    [BouncingScrollSimulation]) before snapping back. [_springStiffness]
///    raises that spring's stiffness above the stock fast-deceleration value
///    (75), so the same velocity crossing the boundary travels less far
///    before the spring pulls it back.
///  * Actively dragging (or two-finger-holding) past the edge is resisted by
///    [frictionFactor]. [_frictionScale] shrinks the stock value (0.26 for
///    [ScrollDecelerationRate.fast]) so the same drag distance moves the
///    content less.
///
/// Raise [_springStiffness] or lower [_frictionScale] to tighten the band
/// further; stock Flutter is stiffness 75 and scale 1.0.
class _TrackpadBouncingPhysics extends BouncingScrollPhysics {
  const _TrackpadBouncingPhysics({super.decelerationRate, super.parent});

  static const _springStiffness = 220.0;
  static const _frictionScale = 0.5;

  @override
  _TrackpadBouncingPhysics applyTo(ScrollPhysics? ancestor) {
    return _TrackpadBouncingPhysics(
      parent: buildParent(ancestor),
      decelerationRate: decelerationRate,
    );
  }

  @override
  double frictionFactor(double overscrollFraction) =>
      super.frictionFactor(overscrollFraction) * _frictionScale;

  @override
  SpringDescription get spring => SpringDescription.withDampingRatio(
    mass: 0.3,
    stiffness: _springStiffness,
    ratio: 1.3,
  );
}
