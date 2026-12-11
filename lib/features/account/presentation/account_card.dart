import 'dart:async';

import 'package:anttila_updater/anttila_updater.dart' show Distribution;
import 'package:encrypted_sync/account/account_keys.dart';
import 'package:encrypted_sync/billing/store_checkout.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/crypto/keyring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/database_provider.dart';
import '../../../services/app_logger.dart';
import '../account_providers.dart';
import '../account_switching.dart';
import '../domain/account_storage.dart';
import '../domain/cloud_config.dart';
import '../domain/library_sync.dart';
import 'account_dialogs.dart';
import 'delete_account_dialog.dart';

/// Settings → Sync: the anttila.dev account the library syncs through, end
/// to end encrypted. Hidden in a build without a cloud.
class AccountCard extends ConsumerWidget {
  const AccountCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(librarySyncProvider).valueOrNull;
    if (sync == null) return const SizedBox.shrink();
    final storage = ref.watch(accountStorageProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([
        sync,
        sync.keys,
        ?storage,
        ?sync.storeCheckout,
      ]),
      builder: (context, _) => AccountPanel(
        sync: sync,
        storage: storage,
        distribution: Distribution.current,
        signOut: () =>
            signOutSaving(ProviderScope.containerOf(context, listen: false)),
      ),
    );
  }
}

/// Where the checkout and the subscription's portal send the browser back.
final _returnUrl = Uri.parse('https://anttila.dev/honyakuai/');

Future<bool> _openInBrowser(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// The card's contents for [sync] as it stands.
class AccountPanel extends StatelessWidget {
  const AccountPanel({
    super.key,
    required this.sync,
    this.storage,
    this.signOut,
    this.distribution = Distribution.direct,
    this.openUrl = _openInBrowser,
  });

  final LibrarySync sync;

  /// Where this build came from. Google Play forbids a link to the
  /// checkout on anttila.dev and sells the plan itself
  /// ([LibrarySync.storeCheckout]); other builds link to it.
  final Distribution distribution;

  /// Each account's library on this device, for the button that lets the
  /// next sign-in take the books added signed out.
  final AccountStorage? storage;

  /// Signs out once the translation run and imports have stopped and saved
  /// and a last sync round has sent that, while a progress dialog shows.
  /// Without it Sign out signs out at once.
  final Future<void> Function()? signOut;

  /// Opens the subscription's checkout and portal pages.
  final Future<bool> Function(Uri url) openUrl;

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
              ..._subscription(context),
              ..._storeState(context),
              if (sync.storage case final use?) ...[
                const SizedBox(height: 12),
                _SpaceUsed(use),
              ],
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
                  // A plan is managed where it was bought: in its store, or
                  // on Polar's page, which Play and App Store builds don't
                  // link to.
                  if (sync.subscription case SyncSubscription(
                    status: SubscriptionStatus.active,
                    granted: false,
                    :final store,
                  ) when store != null || _sellsOnWeb)
                    OutlinedButton(
                      key: const Key('account-manage-subscription'),
                      onPressed: () => store == null
                          ? _manage(context)
                          : openUrl(storeManagePage(store)),
                      child: Text(
                        store == null
                            ? 'Manage subscription'
                            : 'Manage in ${store.title}',
                      ),
                    ),
                  OutlinedButton(
                    key: const Key('account-manage-storage'),
                    onPressed: openAccountPage,
                    child: const Text('Manage storage'),
                  ),
                  TextButton(
                    onPressed: () => _signOut(context),
                    child: const Text('Sign out'),
                  ),
                  TextButton(
                    key: const Key('account-delete'),
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => DeleteAccountDialog(sync: sync),
                    ),
                    child: const Text('Delete account'),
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
      'Sync your library between devices with your anttila.dev account. '
      'It is encrypted on this device, so only you can read it.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    if (storage case final storage? when !storage.unsignedOpenToMerge) ...[
      const SizedBox(height: 8),
      Text(
        'The books added signed out are kept separate: no account takes '
        'them when it signs in.',
        key: const Key('account-unsigned-separate'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const Key('account-allow-merging'),
          onPressed: storage.allowMerging,
          child: const Text('Allow merging'),
        ),
      ),
    ],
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
      LibrarySyncStatus.full =>
        'Cloud space full: changes wait on this device'
            '${when == null ? '' : ' (last synced at $when)'}',
      LibrarySyncStatus.otherAccount =>
        'This device\'s library syncs with another account. Sign in with '
            'that one to sync it.',
      LibrarySyncStatus.unpaid => 'Not syncing: sync needs a subscription',
      LibrarySyncStatus.outdated =>
        'Not syncing: this version is too old to sync. Update HonyakuAI to '
            'sync again; changes wait on this device.',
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

  /// Whether this build may link to the checkout on anttila.dev: all but
  /// those from Google Play and the App Store, which forbid it.
  bool get _sellsOnWeb => !distribution.sellsOnlyInStore;

  /// The account's sync subscription: an offer to subscribe while sync
  /// needs one, and when it runs until once it does.
  List<Widget> _subscription(BuildContext context) {
    final subscription = sync.subscription;
    if (subscription == null) return const [];
    if (subscription.required && !subscription.allowed) {
      final ended = subscription.status == SubscriptionStatus.ended;
      if (sync.storeCheckout case final checkout?) {
        return [
          const SizedBox(height: 12),
          _StoreOffer(sync: sync, checkout: checkout, ended: ended),
        ];
      }
      if (!_sellsOnWeb) {
        return [
          const SizedBox(height: 12),
          _Notice(
            key: const Key('account-subscription-notice'),
            icon: Icons.sync_lock,
            text:
                'Syncing your library between devices needs Anttila Sync, '
                'a plan on your anttila.dev account for every anttila.dev '
                'app. Until then your library stays on this device.',
            actions: [
              TextButton(
                key: const Key('account-paid'),
                onPressed: sync.refreshSubscription,
                child: const Text('I have a plan'),
              ),
            ],
          ),
        ];
      }
      return [
        const SizedBox(height: 12),
        _Notice(
          key: const Key('account-subscription-notice'),
          icon: Icons.sync_lock,
          text: ended
              ? 'Your sync subscription has ended. Renew it to sync your '
                    'library again; everything synced so far stays on your '
                    'devices.'
              : 'Syncing your library between devices is Anttila Sync, '
                    '9 € a year for every device signed in to your account, '
                    'in every anttila.dev app. The first 7 days are free. '
                    'Until then your library stays on this device.',
          actions: [
            TextButton(
              key: const Key('account-paid'),
              onPressed: sync.refreshSubscription,
              child: const Text('I\'ve paid'),
            ),
            TextButton(
              key: const Key('account-subscribe'),
              onPressed: () => _subscribe(context),
              child: Text(ended ? 'Renew' : 'Subscribe'),
            ),
          ],
        ),
      ];
    }
    final until = subscription.activeUntil;
    final date = until == null ? null : _day(until.toLocal());
    final plan = switch (subscription.plan) {
      SyncPlan.sluggerCollab => 'Slugger Collab, which includes sync,',
      _ => 'Anttila Sync',
    };
    final text = switch (subscription) {
      SyncSubscription(granted: true) => 'Sync is included with this account',
      SyncSubscription(status: SubscriptionStatus.active, trial: true)
          when date != null =>
        '$plan free trial until $date',
      SyncSubscription(status: SubscriptionStatus.active) when date != null =>
        '$plan paid until $date',
      _ => null,
    };
    if (text == null) return const [];
    return [
      const SizedBox(height: 4),
      Text(
        text,
        key: const Key('account-subscription'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ];
  }

  static String _day(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}';

  /// How a purchase in the store stands while it is under way, or why it
  /// didn't go through.
  List<Widget> _storeState(BuildContext context) {
    final text = switch (sync.storeCheckout?.status) {
      StoreCheckoutStatus.pending ||
      StoreCheckoutStatus.saving => 'Waiting for the store…',
      StoreCheckoutStatus.taken =>
        'This purchase belongs to another anttila.dev account. Sign in to '
            'that account to use it.',
      StoreCheckoutStatus.failed =>
        'The store couldn\'t finish the purchase. Try again, or restore '
            'purchases.',
      _ => null,
    };
    if (text == null) return const [];
    return [
      const SizedBox(height: 8),
      Text(
        text,
        key: const Key('account-store-state'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ];
  }

  Future<void> _subscribe(BuildContext context) async {
    final Uri? url;
    try {
      url = await sync.billing.checkoutPlan(
        SyncPlan.sync,
        returnUrl: _returnUrl,
      );
    } on CloudException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open the checkout: ${e.message}')),
        );
      }
      return;
    }
    if (url == null) {
      // The account has a plan already (bought in another app): nothing to
      // pay, only to read it again.
      await sync.refreshSubscription();
      return;
    }
    await openUrl(url);
    if (!context.mounted) return;
    final done = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finish in your browser'),
        content: const Text(
          'Pay for the subscription on the page that opened. When it is '
          'done, come back and tap Done: sync starts on this device, and on '
          'every other device signed in to your account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('account-checkout-done'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Done'),
          ),
        ],
      ),
    );
    if (done ?? false) await sync.refreshSubscription();
  }

  Future<void> _manage(BuildContext context) async {
    try {
      final url = await sync.billing.subscriptionPortal(returnUrl: _returnUrl);
      if (url != null) await openUrl(url);
    } on CloudException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open your subscription: ${e.message}'),
          ),
        );
      }
    }
  }

  List<Widget> _notices(BuildContext context) => [
    if (_spaceNotice() case final text?) ...[
      const SizedBox(height: 12),
      _Notice(
        key: const Key('account-space-notice'),
        icon: Icons.cloud_off,
        text: text,
        actions: [
          TextButton(
            onPressed: openAccountPage,
            child: const Text('Manage storage'),
          ),
        ],
      ),
    ],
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

  /// What to tell about the account's space, when it is full or nearly.
  String? _spaceNotice() {
    final use = sync.storage;
    final full = sync.status == LibrarySyncStatus.full;
    if (use == null) {
      return full
          ? 'Your cloud space is full, so changes wait on this device.'
          : null;
    }
    if (full && use.usedBytes < use.quota && use.activeNearlyFull) {
      return 'Your active sync space is full. Books nobody has opened for '
          'a few days move to the archive tonight, which frees it, and '
          'changes wait on this device until then. Removing downloads of '
          'books you are done with frees it sooner.';
    }
    if (full || use.nearlyFull) {
      return '${full ? 'Your cloud space is full' : 'Your cloud space is nearly full'}'
          ': ${formatBytes(use.usedBytes)} of ${formatBytes(use.quota)}, '
          'shared by all your anttila.dev apps. Delete books you no longer '
          'need, or see what takes the space on your account page.';
    }
    if (use.activeNearlyFull) {
      return 'Your active sync space is nearly full. Books nobody has '
          'opened for a few days move to the archive tonight to free it.';
    }
    return null;
  }

  Future<void> _signOut(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your books stay on this device and show again when you sign in. '
          'While signed out you see the books added signed out.',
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
    if (!(sure ?? false)) return;
    final signOut = this.signOut;
    if (signOut == null) {
      await sync.auth.signOut();
      sync.requestSync();
      return;
    }
    if (!context.mounted) return;
    final navigator = Navigator.of(context);
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: AlertDialog(
            key: Key('account-signing-out'),
            content: Row(
              children: [
                SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                SizedBox(width: 16),
                Expanded(child: Text('Saving and syncing before signing out…')),
              ],
            ),
          ),
        ),
      ),
    );
    try {
      await signOut();
    } on Object catch (error, stackTrace) {
      // Signed out even so: what is here stays here, and syncs next time.
      AppLogger().w(
        'Saving before signing out failed',
        error: error,
        stackTrace: stackTrace,
      );
      await sync.auth.signOut();
    } finally {
      navigator.pop();
    }
  }
}

/// Opens the account page on the web, where the space each app takes is
/// shown.
Future<void> openAccountPage() =>
    launchUrl(CloudConfig.accountPage, mode: LaunchMode.externalApplication);

/// [bytes] in the largest unit that keeps a number of at least 1: "412 MB".
String formatBytes(int bytes) {
  const units = ['bytes', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final shown = unit == 0 || value >= 10
      ? value.round().toString()
      : value.toStringAsFixed(1);
  return '$shown ${units[unit]}';
}

/// How much of the account's cloud space is used, every app's together.
class _SpaceUsed extends StatelessWidget {
  const _SpaceUsed(this.use);

  final CloudStorageUse use;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final share = use.quota == 0 ? 0.0 : use.usedBytes / use.quota;
    return Column(
      key: const Key('account-space'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Cloud space: ${formatBytes(use.usedBytes)} of '
          '${formatBytes(use.quota)} used, by all your apps',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: share.clamp(0.0, 1.0),
            minHeight: 6,
            color: use.nearlyFull ? theme.colorScheme.error : null,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Books you open on this device download from the cloud; ones '
          'nobody opens for a while move to the cloud\'s archive.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The offer to buy Anttila Sync in the store this build came from, at the
/// store's price, with a way to restore one bought before.
class _StoreOffer extends StatelessWidget {
  const _StoreOffer({
    required this.sync,
    required this.checkout,
    required this.ended,
  });

  final LibrarySync sync;
  final StoreCheckout checkout;

  /// The account had the plan, and it ended.
  final bool ended;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: sync.storePrices(),
    builder: (context, prices) {
      final price = prices.data?[SyncPlan.sync];
      return _Notice(
        key: const Key('account-subscription-notice'),
        icon: Icons.sync_lock,
        text: ended
            ? 'Your sync subscription has ended. Renew it to sync your '
                  'library again; everything synced so far stays on your '
                  'devices.'
            : 'Syncing your library between devices is Anttila Sync'
                  '${price == null ? '' : ', $price a year'}, for every '
                  'device signed in to your account, in every anttila.dev '
                  'app. Until then your library stays on this device.',
        actions: [
          TextButton(
            key: const Key('account-restore'),
            onPressed: () => _run(context, checkout.restore),
            child: const Text('Restore purchases'),
          ),
          TextButton(
            key: const Key('account-subscribe'),
            onPressed: () => _run(context, () => checkout.buy(SyncPlan.sync)),
            child: Text(ended ? 'Renew' : 'Subscribe'),
          ),
        ],
      );
    },
  );

  Future<void> _run(BuildContext context, Future<void> Function() step) async {
    try {
      await step();
    } on Object catch (e) {
      // The store's plugin fails with its own exceptions too.
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('The store couldn\'t open: $e')),
        );
      }
    }
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    super.key,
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
