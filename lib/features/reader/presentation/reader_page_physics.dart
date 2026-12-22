part of 'reader_view.dart';

/// How a page turns, by a tap, the volume buttons or a swipe let go.
const _pageTurnDuration = Duration(milliseconds: 220);
const _pageTurnCurve = Curves.easeOut;

/// Page view physics that finish a swipe as quickly as a tap turns the
/// page. The default ones let go of the page on a spring, which creeps over
/// the last few pixels for most of a second.
class _PageTurnPhysics extends ScrollPhysics {
  const _PageTurnPhysics({super.parent});

  @override
  _PageTurnPhysics applyTo(ScrollPhysics? ancestor) =>
      _PageTurnPhysics(parent: buildParent(ancestor));

  // Dragging to select text must not turn the page.
  @override
  bool get allowSelectionEdgeScrolling => false;

  @override
  bool get allowImplicitScrolling => false;

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    // Past the first or last page the platform's own physics bring it back.
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final width = position.viewportDimension;
    if (width <= 0) return null;
    var page = position.pixels / width;
    final tolerance = toleranceFor(position);
    if (velocity < -tolerance.velocity) {
      page -= 0.5;
    } else if (velocity > tolerance.velocity) {
      page += 0.5;
    }
    final target = page.roundToDouble() * width;
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return _PageTurnSimulation(position.pixels, target);
  }
}

/// Moves the page from [from] to [to] along the curve a tap's turn takes.
class _PageTurnSimulation extends Simulation {
  _PageTurnSimulation(this.from, this.to);

  final double from;
  final double to;

  static final double _seconds =
      _pageTurnDuration.inMicroseconds / Duration.microsecondsPerSecond;

  @override
  double x(double time) => isDone(time)
      ? to
      : from + (to - from) * _pageTurnCurve.transform(time / _seconds);

  @override
  double dx(double time) {
    if (isDone(time)) return 0;
    const step = 0.001;
    return (x(time + step) - x(time)) / step;
  }

  @override
  bool isDone(double time) => time >= _seconds;
}
