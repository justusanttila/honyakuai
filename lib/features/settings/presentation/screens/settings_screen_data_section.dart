part of 'settings_screen.dart';

Widget buildImportExportSection(BuildContext context, WidgetRef ref) {
  return _SectionCard(
    title: 'Import / Export & Data',
    children: [
      Text(
        'Import/export tools will appear here as they are added.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      ElevatedButton.icon(
        icon: const Icon(Icons.delete_forever),
        label: const Text('Reset database (wipe all data)'),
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
        'This will delete all application data and cannot be undone. Continue?',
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
    await AppDatabase.resetDatabase();
    ref.invalidate(databaseProvider);
    ref.read(databaseProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Database reset completed')),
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
