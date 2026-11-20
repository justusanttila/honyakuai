import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Follows the app's navigator and says which full screen page is on top,
/// by its route name. Dialogs and sheets don't count: what shows under
/// them is still the page below.
class TopPageObserver extends NavigatorObserver {
  /// The name of the page on top, or null for a page without a name.
  final ValueNotifier<String?> topPage = ValueNotifier(null);

  final _routes = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _update();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final at = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (at >= 0) {
      if (newRoute == null) {
        _routes.removeAt(at);
      } else {
        _routes[at] = newRoute;
      }
    } else if (newRoute != null) {
      _routes.add(newRoute);
    }
    _update();
  }

  void _update() {
    String? name;
    for (final route in _routes.reversed) {
      if (route is PageRoute) {
        name = route.settings.name;
        break;
      }
    }
    if (name == topPage.value) return;
    // The navigator tells us in the middle of building; listeners rebuild
    // after the frame then.
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks) {
      final next = name;
      SchedulerBinding.instance.addPostFrameCallback(
        (_) => topPage.value = next,
      );
    } else {
      topPage.value = name;
    }
  }
}

/// The observer on the app's navigator.
final appTopPage = TopPageObserver();

/// The app's navigator, for what sits over it rather than inside it.
final appNavigatorKey = GlobalKey<NavigatorState>();
