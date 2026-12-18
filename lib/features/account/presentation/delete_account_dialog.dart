import 'package:encrypted_sync/billing/store_checkout.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/library_sync.dart';

/// Deletes the anttila.dev account once its address is typed, since
/// nothing brings it back. It says the account goes from every anttila.dev
/// app, and which paid plans end with it. App stores ask that an account
/// made in the app can be deleted in it.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key, required this.sync});

  final LibrarySync sync;

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _typed = TextEditingController();
  List<PaidPlan> _plans = const [];

  /// Plans bought in an app store, which deleting the account doesn't end.
  List<StorePlan> _storePlans = const [];
  bool _busy = false;
  String? _error;

  String get _expected => widget.sync.account?.email ?? 'delete';

  bool get _confirmed =>
      _typed.text.trim().toLowerCase() == _expected.toLowerCase();

  @override
  void initState() {
    super.initState();
    widget.sync.billing.paidPlans().then((plans) {
      if (mounted) setState(() => _plans = plans);
    }, onError: (Object _) {});
    widget.sync.billing.storePlans().then((plans) {
      if (mounted) setState(() => _storePlans = plans);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (!_confirmed || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.sync.deleteAccount();
      if (mounted) Navigator.of(context).pop();
    } on CloudException {
      if (mounted) {
        setState(() => _error = 'The account could not be deleted. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _planName(SyncPlan plan) => switch (plan) {
    SyncPlan.sync => 'Anttila Sync',
    SyncPlan.sluggerCollab => 'Slugger Collab',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Delete account?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your anttila.dev account is deleted for good, with everything '
              'it synced. It goes from every anttila.dev app you use it in, '
              'such as ChapterAI, too. The books on this device stay here, '
              'no longer synced, with the ones added signed out.',
            ),
            if (_plans.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Your ${_plans.map((p) => _planName(p.plan)).join(', ')} '
                'plan ends now and isn\'t charged again.',
                key: const Key('account-delete-plans'),
                style: TextStyle(color: scheme.error),
              ),
            ],
            for (final store in {for (final p in _storePlans) p.store}) ...[
              const SizedBox(height: 12),
              Text(
                'Your ${_storePlans.where((p) => p.store == store).map((p) => _planName(p.plan)).join(', ')} '
                'plan from ${store.title} doesn\'t end with the account. '
                'Cancel it in ${store.title} first, or it is charged again.',
                key: Key('account-delete-store-${store.key}'),
                style: TextStyle(color: scheme.error),
              ),
              TextButton(
                onPressed: () => launchUrl(
                  storeManagePage(store),
                  mode: LaunchMode.externalApplication,
                ),
                child: Text('Manage in ${store.title}'),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('account-delete-confirm'),
              controller: _typed,
              enabled: !_busy,
              autocorrect: false,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: widget.sync.account?.email == null
                    ? 'Type delete to confirm'
                    : 'Type your email to confirm',
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _delete(),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 8),
              Text(error, style: TextStyle(color: scheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('account-delete-go'),
          style: TextButton.styleFrom(foregroundColor: scheme.error),
          onPressed: _busy || !_confirmed ? null : _delete,
          child: const Text('Delete account'),
        ),
      ],
    );
  }
}
