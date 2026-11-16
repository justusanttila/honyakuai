part of 'settings_screen.dart';

Widget buildImportExportSection(BuildContext context, WidgetRef ref) {
  return _SectionCard(
    title: 'Import / Export & Data',
    children: [
      Text(
        'A backup holds every project, book, translation, glossary, '
        'setting and API key in one .zip file. Restoring one replaces '
        'what is in the app now, also on another device.',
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
        ],
      ),
      const SizedBox(height: 12),
      ElevatedButton.icon(
        icon: const Icon(Icons.delete_forever),
        label: const Text('Reset database data'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.redAccent,
          foregroundColor: Colors.white,
        ),
        onPressed: () => confirmResetDatabase(context, ref),
      ),
    ],
  );
}

Future<void> confirmResetDatabase(BuildContext context, WidgetRef ref) async {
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
          child: const Text(
            'Delete',
            style: TextStyle(color: Colors.red),
          ),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Database data wiped. Book path cleared.')),
      );
    }
  } catch (e) {
    final msg = e.toString();
    if (!context.mounted) return;

    if (msg.contains('being used by another process') ||
        msg.contains('errno = 32')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Database file is in use. Please restart the app to complete the reset.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to reset database: $e')),
      );
    }
  }
}
