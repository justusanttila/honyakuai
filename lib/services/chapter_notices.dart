import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'app_logger.dart';

/// The app's one set-up of the notification plugin, shared by
/// `WorkNotices` and [ChapterNotices].
class AppNotifications {
  AppNotifications._();

  static final plugin = FlutterLocalNotificationsPlugin();

  static Future<bool>? _ready;

  /// Called with a tapped notification's payload.
  static void Function(String payload)? onTap;

  /// Sets the plugin up once. False where it can't show anything.
  static Future<bool> init() => _ready ??= _init();

  static Future<bool> _init() async {
    if (kIsWeb) return false;
    try {
      // Asking for permission waits until the reader follows something.
      const apple = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_honyakuai'),
          iOS: apple,
          macOS: apple,
          linux: LinuxInitializationSettings(defaultActionName: 'Open'),
          windows: WindowsInitializationSettings(
            appName: 'HonyakuAI',
            appUserModelId: 'Anttila.HonyakuAI',
            guid: '5b0c7c8e-3d0f-4c57-9a55-0c1f6f1f7a42',
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) onTap?.call(payload);
        },
      );
      return true;
    } on Object catch (error) {
      AppLogger().w('Notifications are unavailable', error: error);
      return false;
    }
  }
}

/// Says that a followed novel has new chapters. A tap opens the book.
class ChapterNotices {
  ChapterNotices._();

  static final ChapterNotices instance = ChapterNotices._();

  static const _payload = 'book:';

  bool _started = false;

  /// Sets up notifications in the open app and has taps on them call
  /// [openBook], also the tap that started the app.
  Future<void> init(void Function(String bookId) openBook) async {
    AppNotifications.onTap = (payload) {
      final id = bookOfPayload(payload);
      if (id != null) openBook(id);
    };
    if (!await AppNotifications.init()) return;
    _started = true;
    try {
      final launch = await AppNotifications.plugin
          .getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && payload != null) {
        AppNotifications.onTap?.call(payload);
      }
    } on Object catch (_) {
      // Not every platform can tell what started the app.
    }
  }

  /// The book a notification's [payload] names.
  static String? bookOfPayload(String payload) =>
      payload.startsWith(_payload) ? payload.substring(_payload.length) : null;

  /// Asks for permission to notify, where the system wants to be asked.
  Future<void> askPermission() async {
    if (!_started) return;
    try {
      final plugin = AppNotifications.plugin;
      await plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      await plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true);
      await plugin
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, sound: true);
    } on Object catch (error) {
      AppLogger().w('Could not ask to show notifications', error: error);
    }
  }

  /// A book's notification id: the same in every run, and above the ids of
  /// `WorkNotices`.
  @visibleForTesting
  static int idOf(String bookId) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(bookId)) {
      hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
    }
    return 1000 + hash % 0x3fffffff;
  }

  static String message(int count) =>
      count == 1 ? '1 new chapter' : '$count new chapters';

  /// Shows that [title] has [count] new chapters. Not with the app in
  /// front of the reader, where the library shows it.
  Future<void> show(String bookId, String title, int count) async {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    if (!await AppNotifications.init()) return;
    try {
      await AppNotifications.plugin.show(
        id: idOf(bookId),
        title: title,
        body: message(count),
        payload: '$_payload$bookId',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'new_chapters',
            'New chapters',
            channelDescription:
                'Tells you when a novel you follow has new chapters.',
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
          linux: LinuxNotificationDetails(),
          windows: WindowsNotificationDetails(),
        ),
      );
    } on Object catch (error) {
      AppLogger().w('Could not tell of new chapters', error: error);
    }
  }

  /// Takes [bookId]'s notification away, once the book was opened.
  Future<void> clear(String bookId) async {
    if (!_started) return;
    try {
      await AppNotifications.plugin.cancel(id: idOf(bookId));
    } on Object catch (_) {
      // Nothing was showing.
    }
  }
}
