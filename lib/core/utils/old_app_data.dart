import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Desktop builds made before the app moved to the `dev.anttila` id kept
/// their data under Flutter's placeholder names. On the first start under
/// the new id, that folder is copied over, so nothing has to be restored by
/// hand. (Android cannot do this: a new application id cannot read the old
/// app's folders. There, Settings → Back up all data / Restore backup moves
/// the data.)
Future<void> moveOldDesktopData() async {
  if (!Platform.isWindows && !Platform.isLinux) return;
  try {
    final old = oldDesktopSupportDir(Platform.environment);
    if (old == null) return;
    final current = await getApplicationSupportDirectory();
    await copyOldAppData(from: old, to: current);
  } on Object {
    // A failed copy leaves the old folder as it was; the app starts empty
    // and the data can still be moved with a backup.
  }
}

/// Where the old desktop build kept its support folder, from the
/// environment's [env] variables, or null on other platforms.
Directory? oldDesktopSupportDir(Map<String, String> env, {bool? windows}) {
  windows ??= Platform.isWindows;
  if (windows) {
    final appData = env['APPDATA'];
    if (appData == null || appData.isEmpty) return null;
    return Directory(p.windows.join(appData, 'com.example', 'honyakuai'));
  }
  final dataHome = env['XDG_DATA_HOME'];
  final base = dataHome != null && dataHome.isNotEmpty
      ? dataHome
      : env['HOME'] == null
      ? null
      : p.posix.join(env['HOME']!, '.local', 'share');
  if (base == null) return null;
  return Directory(p.posix.join(base, 'com.example.honyakuai'));
}

/// Copies everything in [from] into [to] when [to] holds no database yet
/// and [from] does. Files already in [to] are kept. The old folder stays,
/// so an older build still finds its data. Returns whether it copied.
Future<bool> copyOldAppData({
  required Directory from,
  required Directory to,
}) async {
  const db = 'app_database.sqlite';
  if (p.equals(from.path, to.path)) return false;
  if (!await File(p.join(from.path, db)).exists()) return false;
  if (await File(p.join(to.path, db)).exists()) return false;

  await to.create(recursive: true);
  await for (final entity in from.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final target = File(
      p.join(to.path, p.relative(entity.path, from: from.path)),
    );
    if (await target.exists()) continue;
    await target.parent.create(recursive: true);
    await entity.copy(target.path);
  }
  return true;
}
