import 'dart:async';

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

  // The navigator can tell us in the middle of building, where listeners
  // may not rebuild. The scheduler's phase doesn't show that for the app's
  // first build, which runs outside a frame, so always wait for the running
  // code to finish.
  void _update() => scheduleMicrotask(() => topPage.value = _topPageName);

  String? get _topPageName {
    for (final route in _routes.reversed) {
      if (route is PageRoute) return route.settings.name;
    }
    return null;
  }
}

/// The observer on the app's navigator.
final appTopPage = TopPageObserver();

/// The app's navigator, for what sits over it rather than inside it.
final appNavigatorKey = GlobalKey<NavigatorState>();
