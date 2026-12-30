import 'dart:async';

import 'package:anttila_updater/anttila_updater.dart' show Distribution;
import 'package:encrypted_sync/account/account_keys.dart';
import 'package:encrypted_sync/billing/store_checkout.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/crypto/keyring.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/presentation/card_actions.dart';
import '../../../core/providers/database_provider.dart';
import '../../../services/app_logger.dart';
import '../account_providers.dart';
import '../account_switching.dart';
import '../domain/account_storage.dart';
import '../domain/cloud_config.dart';
import '../domain/library_sync.dart';
import 'account_dialogs.dart';
import 'delete_account_dialog.dart';

/// Settings → App: the anttila.dev account the library syncs through, end
/// to end encrypted. Hidden in a build without a cloud.
class AccountCard extends ConsumerWidget {
  const AccountCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(librarySyncProvider).value;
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

/// Deletes the signed-in anttila.dev account, after a dialog that says what
/// goes with it. It sits with the other deletions in Settings' Delete &
/// reset card rather than on the account card.
class DeleteAccountButton extends StatelessWidget {
  const DeleteAccountButton({super.key, required this.sync});

  final LibrarySync sync;

  @override
  Widget build(BuildContext context) => DangerButton(
    key: const Key('account-delete'),
    label: 'Delete account',
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) => DeleteAccountDialog(sync: sync),
    ),
  );
}

/// Where the checkout and the subscription's portal send the browser back.
final _returnUrl = Uri.parse('https://anttila.dev/honyakuai');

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

  /// Where this build came from. Google Play and the App Store forbid a
  /// link to the checkout on anttila.dev and sell the plan themselves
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
            Text('anttila.dev account', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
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
                _SpaceUsed(
                  use,
                  actions: [
                    if (_canAddSpace && !use.nearlyFull)
                      TextButton(
                        key: const Key('account-more-space'),
                        onPressed: () => _addSpace(context),
                        child: const Text('More space'),
                      ),
                    // Extra space bought in a store is changed there.
                    if (use.extraUnits > 0 &&
                        sync.storeCheckout == null &&
                        _sellsOnWeb)
                      TextButton(
                        key: const Key('account-remove-space'),
                        onPressed: () => _removeSpace(context, use),
                        child: const Text('Remove 5 GB'),
                      ),
                  ],
                ),
              ],
              ..._notices(context),
              const SizedBox(height: 16),
              CardButtonRow(
                children: [
                  FilledButton.icon(
                    key: const Key('account-sync-now'),
                    onPressed: sync.status == LibrarySyncStatus.syncing
                        ? null
                        : sync.requestSync,
                    icon: const Icon(Icons.sync),
                    label: const Text('Sync now'),
                  ),
                  if (keys.state == AccountKeyState.unlocked)
                    OutlinedButton.icon(
                      onPressed: () => showDevicesDialog(context, keys),
                      icon: const Icon(Icons.devices),
                      label: const Text('Devices'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const Divider(),
              // A plan is managed where it was bought: in its store, or
              // on Polar's page, which Play and App Store builds don't
              // link to.
              if (sync.subscription case SyncSubscription(
                status: SubscriptionStatus.active,
                granted: false,
                :final store,
              ) when store != null || _sellsOnWeb)
                CardActionRow(
                  key: const Key('account-manage-subscription'),
                  icon: Icons.receipt_long,
                  label: store == null
                      ? 'Manage subscription'
                      : 'Manage in ${store.title}',
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () => store == null
                      ? _manage(context)
                      : openUrl(storeManagePage(store)),
                ),
              CardActionRow(
                key: const Key('account-manage-storage'),
                icon: Icons.cloud_outlined,
                label: 'Manage storage',
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: openAccountPage,
              ),
              CardActionRow(
                key: const Key('account-sign-out'),
                icon: Icons.logout,
                label: 'Sign out',
                onTap: () => _signOut(context),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _signedOut(BuildContext context) => [
    Text(
      'Sync your library between devices, end-to-end encrypted.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    if (storage case final storage? when !storage.unsignedOpenToMerge) ...[
      const SizedBox(height: 8),
      Text(
        'Books added signed out stay separate from accounts.',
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
      // The card asks only while signed in: the first round is still
      // checking the account.
      LibrarySyncStatus.signedOut => 'Connecting…',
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
      // Each account has its library, so another one is only open until
      // this account's has opened.
      LibrarySyncStatus.otherAccount when storage != null =>
        'Opening your library…',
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
          _StoreOffer(
            sync: sync,
            checkout: checkout,
            ended: ended,
            openUrl: openUrl,
          ),
        ];
      }
      if (!_sellsOnWeb) {
        return [
          const SizedBox(height: 12),
          _Notice(
            key: const Key('account-subscription-notice'),
            icon: Icons.sync_lock,
            text: 'Syncing needs an Anttila Sync plan on your account.',
            actions: [
              TextButton(
                key: const Key('account-paid'),
                onPressed: sync.refreshSubscription,
                child: const Text('Recheck'),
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
              ? 'Your sync subscription has ended. Renew it to sync again.'
                    '${_keptUntil()}'
              : 'Syncing needs Anttila Sync: 9 € a year for all your '
                    'devices and anttila.dev apps, first 7 days free.',
          actions: [
            TextButton(
              key: const Key('account-paid'),
              onPressed: sync.refreshSubscription,
              child: const Text('Recheck'),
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

  /// When the cloud copy of an account whose plan ended goes, as a
  /// sentence to follow the notice; empty while nothing is due.
  String _keptUntil() => switch (sync.storage?.keptUntil) {
    final until? =>
      ' Your books in the cloud are kept until ${_day(until.toLocal())}; '
          'the copies on your devices stay.',
    _ => '',
  };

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
          'Pay on the page that opened, then come back and tap Done.',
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
          if (_canAddSpace)
            TextButton(
              key: const Key('account-add-space'),
              onPressed: () => _addSpace(context),
              child: Text(
                sync.storeCheckout == null ? 'Add 5 GB' : 'More space',
              ),
            ),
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
            'Approve this device on one that already syncs, or use your '
                'recovery code.',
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
            'Save your recovery code: without it, losing every device '
            'loses your synced library.',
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

  /// What to tell about the account's space: warned at 80%, pictures
  /// stopped at 90%, and full once text alone fills it.
  String? _spaceNotice() {
    final use = sync.storage;
    final full = sync.status == LibrarySyncStatus.full;
    if (use == null) {
      return full
          ? 'Your cloud space is full, so changes wait on this device.'
          : null;
    }
    final used =
        '${formatBytes(use.usedBytes)} of ${formatBytes(use.quota)} used '
        'across your anttila.dev apps';
    if (use.full || (full && !use.activeNearlyFull)) {
      return 'Your cloud space is full ($used), so changes wait on this '
          'device. Delete books you no longer need, or add space.';
    }
    if (full) {
      return 'Your active sync space is full, so changes wait on this '
          'device. Unopened books move to the archive tonight to free it.';
    }
    if (use.picturesStopped) {
      return 'Pictures have stopped syncing ($used). Text keeps syncing; '
          'free some space or add more to sync pictures again.';
    }
    if (use.nearlyFull) {
      return 'Your cloud space is nearly full ($used). Pictures stop '
          'syncing at 90%.';
    }
    if (use.activeNearlyFull) {
      return 'Your active sync space is nearly full. Unopened books move '
          'to the archive tonight to free it.';
    }
    return null;
  }

  /// Whether the account can buy extra space here: it has a plan that
  /// syncs, which extra space only adds to.
  bool get _canAddSpace =>
      (sync.storeCheckout != null || _sellsOnWeb) &&
      sync.subscription?.allowed == true &&
      sync.subscription?.status == SubscriptionStatus.active;

  /// Takes 5 GB off at the next renewal; the space stays until then.
  Future<void> _removeSpace(BuildContext context, CloudStorageUse use) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove 5 GB?'),
        content: const Text(
          'Your space stays as it is until your extra space renews, and is '
          '5 GB smaller from then on. If what you keep in the cloud is '
          'larger by then, pictures stop syncing first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('account-remove-space-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!(sure ?? false)) return;
    try {
      await sync.billing.buySpace(use.extraUnits - 1, returnUrl: _returnUrl);
    } on CloudException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not change your space: ${e.message}')),
        );
      }
      return;
    }
    await sync.refreshSubscription();
    await sync.readStorage(force: true);
  }

  /// Asks which of the store's tiers of extra space to have, at the
  /// store's prices; the one running is marked. Null when none was chosen.
  Future<int?> _chooseTier(BuildContext context, StoreCheckout checkout) async {
    final prices = await checkout.spacePrices().catchError(
      (Object _) => const <int, String>{},
    );
    if (!context.mounted) return null;
    final current = (sync.storage?.extraUnits ?? 0) * 5;
    return showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Extra space'),
        children: [
          for (final gb in storeSpaceTiers)
            SimpleDialogOption(
              key: Key('account-space-tier-$gb'),
              onPressed: gb == current
                  ? null
                  : () => Navigator.pop(context, gb),
              child: Text(
                '$gb GB more'
                '${prices[gb] == null ? '' : ', ${prices[gb]} a year'}'
                '${gb == current ? ' (current)' : ''}',
              ),
            ),
        ],
      ),
    );
  }

  /// Buys 5 GB more: in the store this build came from, or else on Polar's
  /// checkout (or at once, when the account already has extra space).
  Future<void> _addSpace(BuildContext context) async {
    if (sync.storeCheckout case final checkout?) {
      final gb = await _chooseTier(context, checkout);
      if (gb == null) return;
      try {
        await checkout.buySpace(gb);
      } on CloudException catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not add space: ${e.message}')),
          );
        }
      }
      return;
    }
    final Uri? url;
    try {
      url = await sync.billing.buySpace(
        (sync.storage?.extraUnits ?? 0) + 1,
        returnUrl: _returnUrl,
      );
    } on CloudException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not add space: ${e.message}')),
        );
      }
      return;
    }
    if (url != null) {
      await openUrl(url);
      if (!context.mounted) return;
      final done = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Finish in your browser'),
          content: const Text(
            'Pay on the page that opened, then come back and tap Done.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              key: const Key('account-space-done'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      if (!(done ?? false)) return;
    }
    await sync.refreshSubscription();
    await sync.readStorage(force: true);
  }

  Future<void> _signOut(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your books stay on this device for when you sign in again.',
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

/// How much of the account's cloud space is used, every app's together,
/// with the extra space bought and the buttons to change it under the bar.
class _SpaceUsed extends StatelessWidget {
  const _SpaceUsed(this.use, {this.actions = const []});

  final CloudStorageUse use;

  /// Buttons to add or remove extra space, on the line under the bar.
  final List<Widget> actions;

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
          '${formatBytes(use.quota)} used, by all your anttila.dev apps',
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
        if (use.extraUnits > 0 || actions.isNotEmpty)
          Row(
            children: [
              Expanded(
                child: use.extraUnits > 0
                    ? Text(
                        'Includes ${use.extraUnits * 5} GB of extra space',
                        key: const Key('account-extra-space'),
                        style: theme.textTheme.bodySmall,
                      )
                    : const SizedBox.shrink(),
              ),
              ...actions,
            ],
          ),
      ],
    );
  }
}

/// The offer to buy Anttila Sync in the store this build came from, at the
/// store's price, with a way to restore one bought before. Apple wants the
/// terms and the privacy policy linked where a subscription is sold.
class _StoreOffer extends StatelessWidget {
  const _StoreOffer({
    required this.sync,
    required this.checkout,
    required this.ended,
    required this.openUrl,
  });

  static final _terms = Uri.parse('https://anttila.dev/terms');
  static final _privacy = Uri.parse('https://anttila.dev/privacy');

  final LibrarySync sync;
  final StoreCheckout checkout;
  final Future<bool> Function(Uri url) openUrl;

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
            ? 'Your sync subscription has ended. Renew it to sync again.'
            : 'Syncing needs Anttila Sync'
                  '${price == null ? '' : ', $price a year'}, for all your '
                  'devices and anttila.dev apps.',
        actions: [
          TextButton(
            key: const Key('account-terms'),
            onPressed: () => openUrl(_terms),
            child: const Text('Terms of Use'),
          ),
          TextButton(
            key: const Key('account-privacy'),
            onPressed: () => openUrl(_privacy),
            child: const Text('Privacy Policy'),
          ),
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
