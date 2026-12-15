// window_manager 0.7 and screen_retriever 0.4 keep their 0.5 and 0.2 APIs
// in legacy.dart, deprecated, on top of their new native API. Moving to that
// API needs trying on each desktop.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:screen_retriever/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/legacy.dart';

import '../../services/app_logger.dart';

/// Remembers the desktop window's size, position, maximized and full screen
/// state across launches. Taken from Slugger, which tuned it against
/// jitter at launch.
///
/// [restore] opens the window at its *normal* size and position, which are
/// saved only while it is neither maximized nor full screen. A window that
/// was left maximized or full screen then grows into that state once its
/// first frame is up (see [applyExpandedState]), with the system's own
/// animation. Because the window has the normal bounds all along, the system
/// remembers them as the ones to restore to, without any help.
///
/// Positions are kept in physical pixels. `window_manager` speaks logical
/// pixels scaled by the display the window is on, and a window starts on the
/// primary display, so logical positions saved from a display with another
/// scale would put the window on the wrong one.
///
/// Does nothing on mobile or when the plugin is unavailable.
class WindowState with WindowListener {
  WindowState._();

  static const _leftKey = 'window.physicalNormalLeft';
  static const _topKey = 'window.physicalNormalTop';
  static const _widthKey = 'window.normalWidth';
  static const _heightKey = 'window.normalHeight';
  static const _maximizedKey = 'window.maximized';
  static const _fullScreenKey = 'window.fullScreen';

  static const _minSize = Size(400, 560);
  static const _defaultSize = Size(1280, 720);
  static const _saveDelay = Duration(milliseconds: 300);

  static bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS);

  static bool _available = false;

  /// Set by [restore] when the window has to be maximized or made full screen
  /// once its first frame is up (see [applyExpandedState]).
  static bool _pendingMaximize = false;
  static bool _pendingFullScreen = false;

  /// Physical pixels per logical pixel of the display the window is on.
  static double get _pixelRatio =>
      WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;

  Timer? _saveTimer;

  static Future<void> restore() async {
    if (!_isDesktop) return;
    try {
      await windowManager.ensureInitialized();
      _available = true;

      // The runner shows the window on the first frame, so a visible window
      // means this is a hot restart, not a launch. Re-applying the saved state
      // would resize a window that is already in place.
      if (await windowManager.isVisible()) {
        windowManager.addListener(WindowState._());
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final savedWidth = prefs.getDouble(_widthKey);
      final savedHeight = prefs.getDouble(_heightKey);
      final x = prefs.getDouble(_leftKey);
      final y = prefs.getDouble(_topKey);
      final maximized = prefs.getBool(_maximizedKey) ?? false;
      final fullScreen = prefs.getBool(_fullScreenKey) ?? false;

      final size = savedWidth != null && savedHeight != null
          ? Size(
              savedWidth.clamp(_minSize.width, 10000).toDouble(),
              savedHeight.clamp(_minSize.height, 10000).toDouble(),
            )
          : _defaultSize;
      final position = x == null || y == null ? null : Offset(x, y);

      // Decided by the window's centre: its corner can lie just outside the
      // display, in the invisible border of a window at the screen's edge.
      final onScreen =
          position != null &&
          await _isPositionOnVisibleDisplay(
            position + Offset(size.width, size.height) * _pixelRatio / 2,
          );

      // The rest is done here rather than in a callback: the plugin calls it
      // without awaiting, so its work would still be running after this
      // method returned and `runApp` started.
      await windowManager.waitUntilReadyToShow(
        WindowOptions(
          size: size,
          minimumSize: _minSize,
          // A position that is missing, or on a display that is gone (e.g.
          // that monitor was turned off or disconnected), gives a window
          // centered on a screen that is actually active.
          center: !onScreen,
          title: 'HonyakuAI',
        ),
      );
      await windowManager.setMinimumSize(_minSize);
      if (onScreen) {
        await windowManager.setPosition(position / _pixelRatio);
      }
      await windowManager.show();
      await windowManager.focus();
      _pendingFullScreen = fullScreen;
      _pendingMaximize = maximized && !fullScreen;
      if (!_pendingFullScreen && !_pendingMaximize) {
        windowManager.addListener(WindowState._());
      }
    } on MissingPluginException catch (error, stackTrace) {
      _available = false;
      AppLogger().w(
        'window_manager plugin not available; continuing without desktop '
        'window controls',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Maximizes or enters full screen, when [restore] found the window was left
  /// that way. Call after `runApp`.
  ///
  /// The runner shows the window with `SW_SHOWNORMAL` on the first frame,
  /// which undoes any earlier state change, so this waits for that frame and
  /// checks that the state stuck. The window meanwhile has its normal bounds,
  /// so the state grows out of them and the system animates it. That real
  /// size change is also what keeps a grey strip off the right and bottom
  /// edges: maximizing a window whose bounds already match the maximized ones
  /// changes no size, and on Windows the old border stays drawn there.
  ///
  /// The listener is attached only afterwards, so neither the restore nor the
  /// runner's undo is saved as the user's choice.
  static Future<void> applyExpandedState() async {
    if (!_pendingFullScreen && !_pendingMaximize) return;
    final fullScreen = _pendingFullScreen;
    _pendingFullScreen = false;
    _pendingMaximize = false;
    try {
      await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
      for (var attempt = 0; attempt < 5; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
        if (fullScreen) {
          await windowManager.setFullScreen(true);
        } else {
          await windowManager.maximize();
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
        final applied = fullScreen
            ? await windowManager.isFullScreen()
            : await windowManager.isMaximized();
        if (applied) break;
      }
    } finally {
      windowManager.addListener(WindowState._());
    }
  }

  /// Whether [position], in physical pixels, is on a connected display, which
  /// guards against a monitor that was unplugged since the last run.
  static Future<bool> _isPositionOnVisibleDisplay(Offset position) async {
    try {
      final displays = await screenRetriever.getAllDisplays();
      // Without display information, trust the saved position.
      if (displays.isEmpty) return true;
      for (final display in displays) {
        // Each display reports its area in its own logical pixels.
        final scale = (display.scaleFactor ?? 1).toDouble();
        final origin = (display.visiblePosition ?? Offset.zero) * scale;
        final size = (display.visibleSize ?? display.size) * scale;
        if ((origin & size).contains(position)) return true;
      }
      return false;
    } on MissingPluginException {
      return true;
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDelay, () => unawaited(_save()));
  }

  Future<void> _save() async {
    // A minimized window reports off-screen bounds, so keep the last good ones.
    if (await windowManager.isMinimized()) return;
    final prefs = await SharedPreferences.getInstance();
    final maximized = await windowManager.isMaximized();
    final fullScreen = await windowManager.isFullScreen();
    await prefs.setBool(_maximizedKey, maximized);
    await prefs.setBool(_fullScreenKey, fullScreen);
    // A maximized or full screen window reports the display's bounds; the
    // normal ones are those from before, which stay saved.
    if (maximized || fullScreen) return;
    final size = await windowManager.getSize();
    final position = await windowManager.getPosition();
    final ratio = _pixelRatio;
    await prefs.setDouble(_leftKey, position.dx * ratio);
    await prefs.setDouble(_topKey, position.dy * ratio);
    await prefs.setDouble(_widthKey, size.width);
    await prefs.setDouble(_heightKey, size.height);
  }

  @override
  void onWindowResize() => _scheduleSave();

  @override
  void onWindowMove() => _scheduleSave();

  @override
  void onWindowMaximize() => _scheduleSave();

  @override
  void onWindowUnmaximize() => _scheduleSave();

  @override
  void onWindowEnterFullScreen() => _scheduleSave();

  @override
  void onWindowLeaveFullScreen() => _scheduleSave();

  @override
  void onWindowClose() => unawaited(_save());
}

class _ToggleFullScreenIntent extends Intent {
  const _ToggleFullScreenIntent();
}

/// Toggles full screen with F11 on desktop; passes [child] through elsewhere.
class FullScreenShortcut extends StatelessWidget {
  const FullScreenShortcut({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!WindowState._isDesktop) return child;
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.f11): _ToggleFullScreenIntent(),
      },
      child: Actions(
        actions: {
          _ToggleFullScreenIntent: CallbackAction<_ToggleFullScreenIntent>(
            onInvoke: (_) {
              unawaited(_toggle());
              return null;
            },
          ),
        },
        child: child,
      ),
    );
  }

  static Future<void> _toggle() async {
    if (!WindowState._available) return;
    await windowManager.setFullScreen(!await windowManager.isFullScreen());
  }
}
