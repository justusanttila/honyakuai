part of 'settings_screen.dart';

/// Back up everything to one file, or bring a backup back.
class _BackupSection extends ConsumerWidget {
  const _BackupSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _SectionCard(
      title: 'Backup & Restore',
      children: [
        Text(
          'All books, glossaries, settings and API keys in one .zip.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        CardButtonRow(
          children: [
            FilledButton.icon(
              key: const Key('settings-back-up'),
              icon: const Icon(Icons.archive_outlined),
              label: const Text('Back up'),
              onPressed: () => backUpAllData(context, ref),
            ),
            OutlinedButton.icon(
              key: const Key('settings-restore'),
              icon: const Icon(Icons.unarchive_outlined),
              label: const Text('Restore'),
              onPressed: () => restoreBackup(context, ref),
            ),
          ],
        ),
      ],
    );
  }
}

/// What can't be undone, together at the bottom: this device's books, its
/// settings, and the anttila.dev account while one is signed in.
class _DeleteDataSection extends ConsumerWidget {
  const _DeleteDataSection();

  /// Narrower than this, the buttons stack.
  static const double _stackBreakpoint = 480;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(cloudConfiguredProvider)
        ? ref.watch(librarySyncProvider).value
        : null;
    return ListenableBuilder(
      listenable: sync ?? const _Never(),
      builder: (context, _) => _SectionCard(
        title: 'Delete & Reset',
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final buttons = [
                DangerButton(
                  key: const Key('settings-reset-database'),
                  label: 'Delete database',
                  onPressed: () => confirmResetDatabase(context, ref),
                ),
                DangerButton(
                  key: const Key('settings-reset-settings'),
                  label: 'Reset settings',
                  onPressed: () => confirmResetSettings(context, ref),
                ),
                if (sync case final sync? when sync.account != null)
                  DeleteAccountButton(sync: sync),
              ];
              if (constraints.maxWidth < _stackBreakpoint) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, button) in buttons.indexed) ...[
                      if (i > 0) const SizedBox(height: 8),
                      button,
                    ],
                  ],
                );
              }
              return Row(
                children: [
                  for (final (i, button) in buttons.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: button),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// A listenable that never notifies, for while there is no sync to follow.
class _Never implements Listenable {
  const _Never();

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// Puts the options in Settings back to how a new install has them: the
/// translation language, sampling, context, appearance and novel search.
/// The providers, their API keys, the model, the account and the books
/// stay.
Future<void> confirmResetSettings(BuildContext context, WidgetRef ref) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Reset settings?'),
      content: const Text(
        'The translation language, honorifics, sampling, context, appearance and '
        'novel search options go back to their defaults. Your providers, '
        'API keys, model, account and books stay.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(c).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('settings-reset-settings-confirm'),
          onPressed: () => Navigator.of(c).pop(true),
          child: const Text('Reset', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
  if (confirm != true || !context.mounted) return;
  final snacks = Snacks.of(context);
  await resetSettings(ref);
  snacks.success('Settings reset to defaults');
}

/// The defaults [confirmResetSettings] puts back; each provider saves
/// itself.
Future<void> resetSettings(WidgetRef ref) async {
  ref.read(aiTemperatureProvider.notifier).state = 0.3;
  ref.read(aiSamplingProvider.notifier).state = mpa.SamplingSettings.none;
  ref.read(targetLanguageProvider.notifier).state = Languages.english;
  ref.read(honorificsDefaultProvider.notifier).set(Honorifics.keep);
  ref.read(themeModeProvider.notifier).state = ThemeMode.system;
  ref.read(novelSearchIncludeR18Provider.notifier).set(false);
  ref.read(readsOnProvider.notifier).set(false);
  await ref
      .read(translationContextSettingsProvider.notifier)
      .update(const TranslationContextSettings());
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
    // What still writes to the library stops before its file goes, or it
    // would write into the new one; the queued books go with the data.
    ref.read(translationQueueProvider.notifier).clear();
    await stopRunningWork(ProviderScope.containerOf(context, listen: false));

    await AppDatabase.resetDatabase();
    // The library chats stay, but the new library numbers its series anew.
    await closeShelfCards(await databaseFolder());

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
        'downloads them. Library chats are kept only on this device and are '
        'deleted with them. Other settings (API key, language, etc.) will '
        'be kept. Continue?',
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
