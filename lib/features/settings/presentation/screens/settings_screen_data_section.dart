part of 'settings_screen.dart';

Widget buildImportExportSection(BuildContext context, WidgetRef ref) {
  return _SectionCard(
    title: 'Import / Export & Data',
    children: [
      Text(
        'All books, glossaries, settings and API keys in one .zip.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.archive_outlined),
            label: const Text('Back up all data'),
            onPressed: () => backUpAllData(context, ref),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.unarchive_outlined),
            label: const Text('Restore backup'),
            onPressed: () => restoreBackup(context, ref),
          ),
          ElevatedButton.icon(
            key: const Key('settings-reset-database'),
            icon: const Icon(Icons.delete_forever),
            label: const Text('Reset database data'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => confirmResetDatabase(context, ref),
          ),
        ],
      ),
    ],
  );
}

/// Resets the library open now. Signed out, that is the books made signed
/// out. Signed in, it is the account's copy on this device only: the
/// account signs out and its books stay in the account and on its other
/// devices, so signing in again downloads them, as on a new device.
Future<void> confirmResetDatabase(BuildContext context, WidgetRef ref) async {
  final signedIn =
      ref.read(accountStorageProvider)?.slot?.accountId != null &&
      ref.read(librarySyncProvider).value?.auth.account != null;
  if (signedIn) return _resetAccountCopy(context);
  final confirm = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Confirm Reset'),
      content: const Text(
        'This will delete all database content and clear the loaded book path. Other settings (API key, language, etc.) will be kept. Continue?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(c).pop(true),
          child: const Text('Delete', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );

  if (confirm != true || !context.mounted) {
    return;
  }

  try {
    // Stop active translation work before replacing the DB file; the
    // queued books go with the data.
    ref.read(translationQueueProvider.notifier).clear();
    if (ref.read(isTranslatingProvider)) {
      ref.read(translationStateProvider.notifier).cancelTranslation();
    }

    await AppDatabase.resetDatabase();

    // Clear the currently loaded book paths so the chapter list does not
    // re-appear by re-parsing the epub file against the now-empty database.
    final settings = ref.read(settingsServiceProvider);
    await settings.clearEpubPath();
    await settings.clearYamlPath();
    ref.read(epubPathProvider.notifier).state = null;
    ref.read(yamlPathProvider.notifier).state = null;

    // Recreate a fresh database instance and invalidate dependent providers.
    ref.invalidate(databaseProvider);
    ref.read(databaseProvider);
    ref.invalidate(translationStateProvider);
    // The fresh database has no project yet: make one and open it.
    await ref.read(projectControllerProvider).start();

    if (context.mounted) {
      Snacks.of(context).success('Database data wiped. Book path cleared.');
    }
  } catch (e) {
    final msg = e.toString();
    if (!context.mounted) return;

    if (msg.contains('being used by another process') ||
        msg.contains('errno = 32')) {
      Snacks.of(context).error(
        'Database file is in use. Please restart the app to complete the reset.',
      );
    } else {
      Snacks.of(context).error('Failed to reset database: $e');
    }
  }
}

Future<void> _resetAccountCopy(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  Future<bool?> ask(String title, String text, String action) =>
      showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(c).pop(true),
              child: Text(action, style: const TextStyle(color: Colors.red)),
            ),
          ],
        ),
      );

  final confirm = await ask(
    'Confirm Reset',
    'This deletes your books from this device and signs you out. They stay '
        'in your account and on your other devices: signing in again '
        'downloads them. Other settings (API key, language, etc.) will be '
        'kept. Continue?',
    'Delete and Sign Out',
  );
  if (confirm != true || !context.mounted) return;
  if (!await syncBeforeDeleting(container)) {
    if (!context.mounted) return;
    final anyway = await ask(
      'Not Synced',
      'Sync did not go through just now, so what was done on this device '
          'and has not reached your account yet would be lost.',
      'Delete Anyway',
    );
    if (anyway != true) return;
  }
  try {
    await deleteAccountFromDevice(container);
    if (context.mounted) {
      Snacks.of(context).success('Database deleted from this device.');
    }
  } catch (e) {
    if (context.mounted) {
      Snacks.of(context).error('Failed to reset database: $e');
    }
  }
}
