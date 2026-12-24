import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/platform_files.dart';
import '../../../services/app_logger.dart';
import '../../account/account_switching.dart';
import '../../translation/presentation/providers/translation_queue_provider.dart';
import '../../translation/presentation/providers/translation_state_provider.dart';
import '../../translation/presentation/providers/web_novel_imports.dart';
import '../domain/services/app_backup.dart';
import '../../../core/presentation/app_snack_bar.dart';

/// Asks where to save a backup of everything and writes it there.
Future<void> backUpAllData(BuildContext context, WidgetRef ref) async {
  final snacks = Snacks.of(context);
  final prefs = ref.read(sharedPreferencesProvider);
  final secure = ref.read(secureStorageProvider);
  final db = ref.read(databaseProvider);
  try {
    final settings = <String, Object>{
      for (final key in prefs.getKeys())
        if (prefs.get(key) case final Object value) key: value,
    };
    final secrets = await secure.readAll();
    final supportDir = await databaseFolder();
    final documentsDir = await getApplicationDocumentsDirectory();
    if (!context.mounted) return;
    final saved = await _whileBusy(
      context,
      'Writing the backup…',
      () => saveFileWith(
        fileName: AppBackup.fileName(DateTime.now()),
        extension: 'zip',
        dialogTitle: 'Save HonyakuAI backup',
        write: (path) => AppBackup.write(
          zipPath: path,
          db: db,
          supportDir: supportDir,
          documentsDir: documentsDir,
          settings: settings,
          secrets: secrets,
        ),
      ),
    );
    if (saved == null) return;
    snacks.success(
      'Backup saved: $saved. It holds your API keys, so keep it private.',
    );
  } catch (e, st) {
    AppLogger().e('Backup failed', error: e, stackTrace: st);
    snacks.error('Backup failed: $e');
  }
}

/// Lets the user pick a backup, replaces this app's data with it and
/// closes the app, which loads everything fresh when opened again.
Future<void> restoreBackup(BuildContext context, WidgetRef ref) async {
  final snacks = Snacks.of(context);
  if (ref.read(isTranslatingProvider) ||
      ref.read(webNovelImportsProvider).any((i) => i.running)) {
    snacks.warning(
      'Stop the translation and wait for imports to finish first.',
    );
    return;
  }

  final String? path;
  try {
    path = await pickFileWithExtensions(['zip']);
  } on WrongFileTypeException catch (e) {
    snacks.warning('$e.');
    return;
  }
  if (path == null || !context.mounted) return;

  final BackupManifest manifest;
  try {
    manifest = AppBackup.readManifest(path);
  } catch (e) {
    snacks.error('$e');
    return;
  }
  if (!context.mounted) return;

  final made = MaterialLocalizations.of(
    context,
  ).formatMediumDate(manifest.createdAt.toLocal());
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Restore backup?'),
      content: Text(
        'The backup from $made replaces all books, translations, glossaries '
        'and settings in this app. HonyakuAI closes when it is done; open '
        'it again to continue.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(c).pop(true),
          child: const Text('Restore'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final container = ProviderScope.containerOf(context, listen: false);

  try {
    await _whileBusy(context, 'Restoring the backup…', () async {
      ref.read(translationQueueProvider.notifier).clear();
      // Nothing may write to the library while its files are replaced.
      await stopLibraryWork(container);
      final supportDir = await databaseFolder();
      final documentsDir = await getApplicationDocumentsDirectory();
      final moves = PathMove.between(
        manifest,
        supportDir: supportDir,
        documentsDir: documentsDir,
      );

      await AppDatabase.closeShared();
      await AppBackup.restoreFiles(
        zipPath: path!,
        supportDir: supportDir,
        documentsDir: documentsDir,
      );
      final db = AppDatabase();
      await AppBackup.movePaths(db, moves);
      await AppDatabase.closeShared();

      final prefs = ref.read(sharedPreferencesProvider);
      for (final key in prefs.getKeys().toList()) {
        if (!AppBackup.isDeviceSetting(key)) await prefs.remove(key);
      }
      final settings = AppBackup.moveSettingPaths(manifest.settings, moves);
      for (final MapEntry(:key, :value) in settings.entries) {
        switch (value) {
          case String():
            await prefs.setString(key, value);
          case bool():
            await prefs.setBool(key, value);
          case int():
            await prefs.setInt(key, value);
          case double():
            await prefs.setDouble(key, value);
          case List<String>():
            await prefs.setStringList(key, value);
        }
      }
      final secure = ref.read(secureStorageProvider);
      for (final MapEntry(:key, :value) in manifest.secrets.entries) {
        await secure.write(key: key, value: value);
      }
    });
  } catch (e, st) {
    AppLogger().e('Restore failed', error: e, stackTrace: st);
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: const Text('Restore failed'),
          content: Text(
            '$e\n\nClose HonyakuAI and open it again before trying once more.',
          ),
          actions: [
            TextButton(
              onPressed: () => exit(0),
              child: const Text('Close app'),
            ),
          ],
        ),
      );
    }
    return;
  }

  if (!context.mounted) exit(0);
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      title: const Text('Backup restored'),
      content: const Text(
        'HonyakuAI closes now. Open it again to see your restored books.',
      ),
      actions: [
        TextButton(onPressed: () => exit(0), child: const Text('Close app')),
      ],
    ),
  );
  exit(0);
}

/// Runs [work] behind a dialog that says what is going on.
Future<T> _whileBusy<T>(
  BuildContext context,
  String label,
  Future<T> Function() work,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 20),
              Expanded(child: Text(label)),
            ],
          ),
        ),
      ),
    ),
  );
  try {
    return await work();
  } finally {
    navigator.pop();
  }
}
