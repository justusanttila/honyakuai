import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'app_logger.dart';
import 'background_work.dart';
import 'chapter_notices.dart';

/// Says that a translation run, an import, a Find a novel reply, a book
/// Assistant reply or a synopsis translation finished or failed while
/// HonyakuAI was in the background.
///
/// A notice is only shown when [BackgroundWork.isAway], so nothing changes
/// while the app is open, and the background setting turns these off with
/// the background work itself. Each kind of work has one notice that the
/// next one replaces. Coming back to the app clears them, since the results
/// are on screen there. The reader's next chapter, which HonyakuAI loads and
/// translates by itself, has a notice only when that failed.
class WorkNotices with WidgetsBindingObserver {
  WorkNotices._();

  static final WorkNotices instance = WorkNotices._();

  /// Notice ids, one per kind of work.
  static const translation = 1;
  static const syosetuImport = 2;
  static const translationQueue = 3;
  static const novelSearch = 4;
  static const assistant = 5;
  static const bookDetails = 6;

  final _plugin = AppNotifications.plugin;
  bool _initialized = false;

  static const _androidChannel = 'finished_work';

  Future<void> init() async {
    if (_initialized || !BackgroundWork.instance.isSupported) return;
    _initialized = true;
    try {
      if (!await AppNotifications.init()) {
        _initialized = false;
        return;
      }
      WidgetsBinding.instance.addObserver(this);
      await _clear();
    } on Object catch (error) {
      _initialized = false;
      AppLogger().w('Work notices are unavailable', error: error);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_clear());
  }

  /// Removes the notices still in the notification shade. The background
  /// work's own notification lives in another channel and stays.
  Future<void> _clear() async {
    try {
      await _plugin.cancel(id: translation);
      await _plugin.cancel(id: syosetuImport);
      await _plugin.cancel(id: translationQueue);
      await _plugin.cancel(id: novelSearch);
      await _plugin.cancel(id: assistant);
      await _plugin.cancel(id: bookDetails);
    } on Object catch (error) {
      AppLogger().w('Could not clear work notices', error: error);
    }
  }

  /// Shows [message] under [title] if the app is in the background.
  Future<void> show({
    required int id,
    required String title,
    required String message,
  }) async {
    if (!_initialized || !BackgroundWork.instance.isAway) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: message,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _androidChannel,
            'Finished work',
            channelDescription:
                'Tells you when a translation run or an import finished or '
                'failed while HonyakuAI was in the background.',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            category: AndroidNotificationCategory.status,
          ),
        ),
      );
    } on Object catch (error) {
      AppLogger().w('Could not show a work notice', error: error);
    }
  }
}
