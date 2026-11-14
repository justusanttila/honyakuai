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

  static const _defaultText =
      'Keeps going while HonyakuAI is in the background.';

  /// The manifest meta-data that names the notification's status bar icon.
  static const _androidIconMetaData = 'fi.justusanttila.honyakuai.WORK_ICON';

  SharedPreferences? _prefs;
  bool _initialized = false;
  bool _enabled = true;

  /// Held work by key, oldest first; the newest names the notification.
  final LinkedHashMap<Object, String> _holders = LinkedHashMap();

  /// The second line of the notification by key, when the work has one.
  final Map<Object, String> _details = {};

  /// Whether the service is running, and the label and text it shows.
  bool _active = false;
  String? _activeLabel;
  String? _activeText;
  Future<void> _queue = Future.value();

  AppLifecycleState? _lifecycle;

  /// Whether HonyakuAI asked for notifications since it started.
  bool _askedNotifications = false;

  /// Why the notification could not be shown last time, if it could not.
  String? problem;

  /// The app's state now. The cached value can be null when HonyakuAI
  /// started before Flutter heard the first lifecycle event.
  AppLifecycleState? get _state =>
      _lifecycle ?? WidgetsBinding.instance.lifecycleState;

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
        // Left unset on purpose. Setting it makes the plugin (11.0.3) stop
        // the service as soon as the app's activity pauses, which is the
        // moment it goes to the background. android:stopWithTask in the
        // manifest ends the service when the app is swiped away instead.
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
    if (!_holders.containsKey(key)) {
      AppLogger().i('Background work held: $label');
    }
    _holders[key] = label;
    _reconcile();
  }

  /// Sets the notification's second line for the work under [key], such as
  /// what the model is doing now. Null goes back to the default text.
  void describe(Object key, String? detail) {
    if (!_holders.containsKey(key) || _details[key] == detail) return;
    if (detail == null) {
      _details.remove(key);
    } else {
      _details[key] = detail;
    }
    _reconcile();
  }

  bool isHeld(Object key) => _holders.containsKey(key);

  void release(Object key) {
    _details.remove(key);
    if (_holders.remove(key) != null) _reconcile();
  }

  /// Whether Android lets HonyakuAI show notifications. Android 13 and
  /// later hide even the background work notification without it.
  Future<bool> notificationsAllowed() async {
    if (!_initialized) return true;
    return await FlutterForegroundTask.checkNotificationPermission() ==
        NotificationPermission.granted;
  }

  /// Asks Android for notifications; true when they are allowed after.
  Future<bool> requestNotifications() async {
    if (!_initialized) return true;
    _askedNotifications = true;
    return await FlutterForegroundTask.requestNotificationPermission() ==
        NotificationPermission.granted;
  }

  /// Whether Android's battery saving leaves HonyakuAI alone. When it
  /// doesn't, Android can cut the network of a run in the background
  /// ("Connection to … failed") even with the notification showing.
  Future<bool> batteryUnrestricted() async {
    if (!_initialized) return true;
    return FlutterForegroundTask.isIgnoringBatteryOptimizations;
  }

  /// Asks Android to stop battery saving for HonyakuAI; true when it is
  /// off after.
  Future<bool> requestBatteryUnrestricted() async {
    if (!_initialized) return true;
    await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    return FlutterForegroundTask.isIgnoringBatteryOptimizations;
  }

  /// Whether the app is in the background or the screen is off while
  /// background work is allowed, so a finished run is worth a notification.
  bool get isAway =>
      _initialized &&
      _enabled &&
      (_state == AppLifecycleState.hidden ||
          _state == AppLifecycleState.paused);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycle = state;
    AppLogger().i('App ${state.name}; background work held: ${_holders.length}');
    // Make sure the service is still there whenever the app comes or goes.
    if (_holders.isNotEmpty) _reconcile(force: true);
  }

  void _reconcile({bool force = false}) {
    if (!_initialized) return;
    _queue = _queue.then((_) => _apply(force: force)).catchError((Object error) {
      AppLogger().w('Background work could not be updated', error: error);
    });
  }

  Future<void> _apply({bool force = false}) async {
    final want = _enabled && _holders.isNotEmpty;
    final key = want ? _holders.keys.last : null;
    final label = want ? _holders[key] : null;
    final text = want ? (_details[key] ?? _defaultText) : null;
    if (!force &&
        want == _active &&
        label == _activeLabel &&
        text == _activeText) {
      return;
    }
    if (!want) {
      if (_active) {
        await FlutterForegroundTask.stopService();
        AppLogger().i('Background work service stopped');
      }
      _active = false;
      _activeLabel = null;
      _activeText = null;
      return;
    }
    if (_active && !await FlutterForegroundTask.isRunningService) {
      // Android (or the plugin) ended the service while work still runs:
      // start it again rather than updating a notification that is gone.
      AppLogger().w('Background work service was stopped; starting it again');
      _active = false;
    }
    if (want == _active && label == _activeLabel && text == _activeText) {
      return;
    }
    if (_active) {
      await FlutterForegroundTask.updateService(
        notificationTitle: label,
        notificationText: text,
      );
      _activeLabel = label;
      _activeText = text;
      return;
    }
    await _askForNotifications();
    // A service left over from a run that ended without stopping it would
    // make startService fail; take it over instead.
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.updateService(
        notificationTitle: label,
        notificationText: text,
      );
    } else {
      final result = await FlutterForegroundTask.startService(
        serviceTypes: const [ForegroundServiceTypes.dataSync],
        notificationTitle: label!,
        notificationText: text!,
        notificationIcon: const NotificationIcon(
          metaDataName: _androidIconMetaData,
        ),
      );
      if (result is ServiceRequestFailure) {
        problem = 'The background service did not start: ${result.error}';
        AppLogger().w(
          'Background work service did not start',
          error: result.error,
        );
        return;
      }
    }
    AppLogger().i('Background work service running: $label');
    _active = true;
    _activeLabel = label;
    _activeText = text;
  }

  /// Android 13 and later hide the service's notification until
  /// notifications are allowed, including the ones saying a run finished.
  /// The work runs either way. HonyakuAI asks when work starts with the app
  /// open, at most once per launch; Android itself stops showing the
  /// question after it was declined twice.
  Future<void> _askForNotifications() async {
    final permission =
        await FlutterForegroundTask.checkNotificationPermission();
    if (permission == NotificationPermission.granted) {
      problem = null;
      return;
    }
    final visible = _state == null || _state == AppLifecycleState.resumed;
    if (!_askedNotifications &&
        visible &&
        permission != NotificationPermission.permanently_denied) {
      _askedNotifications = true;
      if (await FlutterForegroundTask.requestNotificationPermission() ==
          NotificationPermission.granted) {
        problem = null;
        return;
      }
    }
    problem =
        'Notifications are off for HonyakuAI, so Android hides the progress '
        'notification. The work still runs.';
  }
}
