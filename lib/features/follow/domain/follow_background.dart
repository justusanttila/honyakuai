import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:workmanager/workmanager.dart';

import '../../../services/app_logger.dart';
import '../../../services/chapter_notices.dart';
import 'follow_check.dart';
import 'followed_novel.dart';

/// Runs in an isolate of its own, started by Android or iOS while the app
/// is closed. It reads the list of followed novels, asks their sites and
/// shows a notification; it never opens the library.
@pragma('vm:entry-point')
void followBackgroundMain() {
  Workmanager().executeTask((_, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    try {
      await runFollowCheck(
        FollowFiles(await getApplicationSupportDirectory()),
        FollowCheck(),
        notify: (novel, count) =>
            ChapterNotices.instance.show(novel.bookId, novel.title, count),
      );
    } on Object catch (error) {
      AppLogger().w('The check for new chapters failed', error: error);
    }
    // The next one is hours away; there is nothing to retry sooner.
    return true;
  });
}

/// Has the phone check followed novels about every 12 hours with the app
/// closed. Desktops check only while the app is open.
class FollowBackground {
  const FollowBackground();

  /// Also named in the iOS Info.plist.
  static const taskId = 'dev.anttila.honyakuai.follow';

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Turns the checks on while something is followed, and off after.
  Future<void> schedule(bool on) async {
    if (!isSupported) return;
    try {
      final work = Workmanager();
      await work.initialize(followBackgroundMain);
      if (!on) {
        await work.cancelByUniqueName(taskId);
        return;
      }
      await work.registerPeriodicTask(
        taskId,
        taskId,
        frequency: const Duration(hours: 12),
        initialDelay: const Duration(hours: 12),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } on Object catch (error) {
      AppLogger().w('Could not set up background checks', error: error);
    }
  }
}
