import 'package:encrypted_sync/account/account_keys.dart';
import 'package:encrypted_sync/crypto/keyring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account_providers.dart';
import '../domain/library_sync.dart';
import 'account_dialogs.dart';

/// Settings → Sync: the Anttila.dev account the library syncs through, end
/// to end encrypted. Hidden in a build without a cloud.
class AccountCard extends ConsumerWidget {
  const AccountCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(librarySyncProvider).valueOrNull;
    if (sync == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([sync, sync.keys]),
      builder: (context, _) => AccountPanel(sync: sync),
    );
  }
}

/// The card's contents for [sync] as it stands.
class AccountPanel extends StatelessWidget {
  const AccountPanel({super.key, required this.sync});

  final LibrarySync sync;

  AccountKeys get keys => sync.keys;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final account = sync.account;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Sync',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            if (account == null)
              ..._signedOut(context)
            else ...[
              Text('Signed in as ${account.email ?? account.id}'),
              const SizedBox(height: 4),
              Text(
                _statusText(),
                key: const Key('account-status'),
                style: theme.textTheme.bodySmall,
              ),
              ..._notices(context),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const Key('account-sync-now'),
                    onPressed: sync.status == LibrarySyncStatus.syncing
                        ? null
                        : sync.requestSync,
                    icon: const Icon(Icons.sync),
                    label: const Text('Sync now'),
                  ),
                  if (keys.state == AccountKeyState.unlocked)
                    OutlinedButton(
                      onPressed: () => showDevicesDialog(context, keys),
                      child: const Text('Devices'),
                    ),
                  TextButton(
                    onPressed: () => _signOut(context),
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _signedOut(BuildContext context) => [
    Text(
      'Sync your series, books, translations, glossaries and pictures '
      'between your devices with your Anttila.dev account (the one Slugger '
      'and ChapterAI use). Everything is encrypted on this device, so '
      'nobody else can read it.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: 12),
    Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.icon(
        key: const Key('account-sign-in'),
        onPressed: () async {
          if (await showSignInDialog(context, sync.auth)) sync.requestSync();
        },
        icon: const Icon(Icons.login),
        label: const Text('Sign in or create account'),
      ),
    ),
  ];

  String _statusText() {
    final last = sync.lastSynced;
    final when = last == null ? null : _time(last.toLocal());
    return switch (sync.status) {
      LibrarySyncStatus.signedOut => 'Signed out',
      LibrarySyncStatus.locked => 'Waiting for this device to be approved',
      LibrarySyncStatus.syncing => 'Syncing…',
      LibrarySyncStatus.synced => 'Synced${when == null ? '' : ' at $when'}',
      LibrarySyncStatus.offline =>
        'Offline: the library syncs when the cloud is back'
            '${when == null ? '' : ' (last at $when)'}',
      LibrarySyncStatus.failed =>
        'Sync stopped: ${sync.error ?? 'unknown error'}',
      LibrarySyncStatus.otherAccount =>
        'This device\'s library syncs with another account. Sign in with '
            'that one to sync it.',
    };
  }

  static String _time(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    final now = DateTime.now();
    final clock = '${two(t.hour)}:${two(t.minute)}';
    if (t.year == now.year && t.month == now.month && t.day == now.day) {
      return clock;
    }
    return '${t.year}-${two(t.month)}-${two(t.day)} $clock';
  }

  List<Widget> _notices(BuildContext context) => [
    if (keys.state == AccountKeyState.needsUnlock) ...[
      const SizedBox(height: 12),
      _Notice(
        icon: Icons.phonelink_lock,
        text: switch (keys.approvalStep) {
          ApprovalStep.comparing =>
            'Check that your other device shows this code, and approve it '
                'there.',
          ApprovalStep.declined => 'Another device turned this one away.',
          _ =>
            'Open HonyakuAI on a device that already syncs to let this one '
                'in, or use your recovery code.',
        },
        code: keys.approvalStep == ApprovalStep.comparing
            ? keys.approvalCode
            : null,
        actions: [
          if (keys.approvalStep == ApprovalStep.declined)
            TextButton(
              onPressed: keys.askAgain,
              child: const Text('Ask again'),
            ),
          TextButton(
            key: const Key('account-use-recovery'),
            onPressed: () async {
              if (await showRecoverDialog(context, keys)) sync.requestSync();
            },
            child: const Text('Use recovery code'),
          ),
        ],
      ),
    ],
    if (keys.state == AccountKeyState.unlocked && !keys.recoveryConfirmed) ...[
      const SizedBox(height: 12),
      _Notice(
        icon: Icons.key,
        text:
            'Save your recovery code. Without it, losing every device '
            'loses the synced copy of your library.',
        actions: [
          TextButton(
            key: const Key('account-save-recovery'),
            onPressed: () => showRecoveryCodeDialog(context, keys),
            child: const Text('Save recovery code'),
          ),
        ],
      ),
    ],
    for (final request in keys.pendingDevices) ...[
      const SizedBox(height: 12),
      _Notice(
        icon: Icons.devices,
        text: '${request.name} wants to sync your library.',
        actions: [
          TextButton(
            onPressed: () => showApproveDialog(context, keys, request),
            child: const Text('Review'),
          ),
        ],
      ),
    ],
  ];

  Future<void> _signOut(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your books stay on this device. Changes made while signed out '
          'sync when you sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (sure ?? false) {
      await sync.auth.signOut();
      sync.requestSync();
    }
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.text,
    this.code,
    this.actions = const [],
  });

  final IconData icon;
  final String text;

  /// A code to compare with another device, shown large under [text].
  final String? code;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: scheme.onSecondaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(color: scheme.onSecondaryContainer),
                ),
              ),
            ],
          ),
          if (code case final code?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(child: ApprovalCodeText(code)),
            ),
          if (actions.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(children: actions),
            ),
        ],
      ),
    );
  }
}
