import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_logger.dart';

/// Keeps a translation run or a Syosetu import going while the phone's
/// screen is off or HonyakuAI is in the background.
///
/// Work announces itself with [hold] and [release]; while anything is held,
/// Android runs a foreground service with a notification naming the newest
/// piece of work, which keeps the process, its network and the CPU awake.
/// The work itself stays in the app's own isolate.
///
/// Nothing happens until [init] has run, so tests and desktop builds get a
/// plain pass-through.
class BackgroundWork with WidgetsBindingObserver {
  BackgroundWork._();

  static final BackgroundWork instance = BackgroundWork._();

  static const _enabledKey = 'background_work_enabled';
  static const _askedNotificationsKey = 'background_work_notifications_asked';

  /// The manifest meta-data that names the notification's status bar icon.
  static const _androidIconMetaData = 'fi.justusanttila.honyakuai.WORK_ICON';

  SharedPreferences? _prefs;
  bool _initialized = false;
  bool _enabled = true;

  /// Held work by key, oldest first; the newest names the notification.
  final LinkedHashMap<Object, String> _holders = LinkedHashMap();

  /// Whether the service is running, and the label it shows.
  bool _active = false;
  String? _activeLabel;
  Future<void> _queue = Future.value();

  AppLifecycleState? _lifecycle;

  /// Whether this device needs (and offers) background work. Desktops keep
  /// running anyway.
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Whether work is allowed to continue in the background.
  bool get enabled => _enabled;

  /// Reads the setting and starts watching the app's lifecycle. Called once
  /// from main().
  void init(SharedPreferences prefs) {
    if (_initialized || !isSupported) return;
    _initialized = true;
    _prefs = prefs;
    _enabled = prefs.getBool(_enabledKey) ?? true;
    _lifecycle = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'background_work',
        channelName: 'Background work',
        channelDescription:
            'Shown while HonyakuAI keeps translating or importing with the '
            'app in the background.',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWakeLock: true,
        allowWifiLock: true,
        // The work lives in the app's own isolate; a service restarted
        // after the app was killed would have nothing to keep alive.
        allowAutoRestart: false,
        stopWithTask: true,
      ),
    );
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    await _prefs?.setBool(_enabledKey, value);
    _reconcile();
  }

  /// Marks work under [key] as running, described by [label] in the
  /// notification. Holding the same key again only updates its label.
  void hold(Object key, String label) {
    if (_holders[key] == label) return;
    _holders[key] = label;
    _reconcile();
  }

  bool isHeld(Object key) => _holders.containsKey(key);

  void release(Object key) {
    if (_holders.remove(key) != null) _reconcile();
  }

  /// Whether the app is in the background or the screen is off while
  /// background work is allowed, so a finished run is worth a notification.
  bool get isAway =>
      _initialized &&
      _enabled &&
      (_lifecycle == AppLifecycleState.hidden ||
          _lifecycle == AppLifecycleState.paused);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
  }

  void _reconcile() {
    if (!_initialized) return;
    _queue = _queue.then((_) => _apply()).catchError((Object error) {
      AppLogger().w('Background work could not be updated', error: error);
    });
  }

  Future<void> _apply() async {
    final want = _enabled && _holders.isNotEmpty;
    final label = want ? _holders.values.last : null;
    if (want == _active && label == _activeLabel) return;
    if (!want) {
      if (_active) await FlutterForegroundTask.stopService();
      _active = false;
      _activeLabel = null;
      return;
    }
    if (_active) {
      await FlutterForegroundTask.updateService(notificationTitle: label);
      _activeLabel = label;
      return;
    }
    await _askForNotificationsOnce();
    final result = await FlutterForegroundTask.startService(
      serviceTypes: const [ForegroundServiceTypes.dataSync],
      notificationTitle: label!,
      notificationText: 'Keeps going while HonyakuAI is in the background.',
      notificationIcon: const NotificationIcon(
        metaDataName: _androidIconMetaData,
      ),
    );
    if (result is ServiceRequestFailure) {
      AppLogger().w(
        'Background work service did not start',
        error: result.error,
      );
      return;
    }
    _active = true;
    _activeLabel = label;
  }

  /// Android 13 and later hide the service's notification until
  /// notifications are allowed, including the ones saying a run finished.
  /// The work runs either way, so HonyakuAI asks once and then leaves the
  /// choice alone.
  Future<void> _askForNotificationsOnce() async {
    final prefs = _prefs;
    if (prefs == null || prefs.getBool(_askedNotificationsKey) == true) {
      return;
    }
    if (_lifecycle != AppLifecycleState.resumed) return;
    await prefs.setBool(_askedNotificationsKey, true);
    final permission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (permission != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
  }
}
