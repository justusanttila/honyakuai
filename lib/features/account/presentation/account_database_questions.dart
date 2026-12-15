import 'dart:async';

import 'package:account_databases/account_databases.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/top_page.dart';
import '../../../core/providers/database_provider.dart';
import '../../../services/app_logger.dart';
import '../account_switching.dart';
import '../domain/account_storage.dart';

/// Follows the signed-in account (see [accountSwitchingProvider]) and asks
/// the questions the libraries wait on over whatever is on screen, one at a
/// time. Neither can be dismissed: the books it is about stay where they
/// are until it is answered.
class AccountDatabaseQuestions extends ConsumerStatefulWidget {
  const AccountDatabaseQuestions({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AccountDatabaseQuestions> createState() =>
      _AccountDatabaseQuestionsState();
}

class _AccountDatabaseQuestionsState
    extends ConsumerState<AccountDatabaseQuestions> {
  AccountStorage? _storage;
  AccountDatabaseQuestion? _showing;

  @override
  void initState() {
    super.initState();
    _storage = ref.read(accountStorageProvider)?..addListener(_later);
    _later();
  }

  @override
  void dispose() {
    _storage?.removeListener(_later);
    super.dispose();
  }

  void _later() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _consider();
  });

  void _consider() {
    final storage = _storage;
    final question = storage?.question;
    if (storage == null || question == null || _showing != null) return;
    final context = appNavigatorKey.currentContext;
    if (context == null) return _later();
    _showing = question;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PopScope(
          canPop: false,
          child: switch (question) {
            MergeUnsignedQuestion(:final accountId) => MergeUnsignedDialog(
              storage: storage,
              accountId: accountId,
            ),
            AccountDeletedQuestion(:final accountId) => AccountDeletedDialog(
              storage: storage,
              accountId: accountId,
            ),
          },
        ),
      ).whenComplete(() {
        _showing = null;
        _later();
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keeps following the account while the app runs.
    ref.watch(accountSwitchingProvider);
    return widget.child;
  }
}

/// The first sign-in with books added signed out: merge them into the
/// account, or keep them apart from every account.
class MergeUnsignedDialog extends StatelessWidget {
  const MergeUnsignedDialog({
    super.key,
    required this.storage,
    required this.accountId,
  });

  final AccountStorage storage;
  final String accountId;

  @override
  Widget build(BuildContext context) {
    final account = storage.labelOf(accountId) ?? 'this account';
    return _QuestionDialog(
      key: const Key('merge-unsigned'),
      title: 'Merge books added signed out?',
      message:
          'This device has books, series and glossaries added while signed '
          'out. Merge them into $account to sync them, or keep them '
          'separate: they stay on this device and show when you sign out, '
          'and no account takes them until you allow merging.',
      secondLabel: 'Keep separate',
      second: storage.keepUnsignedSeparate,
      firstLabel: 'Merge',
      first: storage.mergeUnsigned,
    );
  }
}

/// An account whose books are on this device was deleted elsewhere: keep
/// them as this device's, or delete them.
class AccountDeletedDialog extends StatelessWidget {
  const AccountDeletedDialog({
    super.key,
    required this.storage,
    required this.accountId,
  });

  final AccountStorage storage;
  final String accountId;

  @override
  Widget build(BuildContext context) {
    final account = storage.labelOf(accountId) ?? 'An account';
    return _QuestionDialog(
      key: const Key('account-deleted'),
      title: 'Account deleted',
      message:
          '$account was deleted, on another device or in another app. Its '
          'books are still on this device. Keep them here with the books '
          'added signed out, or delete them from this device.',
      secondLabel: 'Delete from this device',
      second: () => storage.deleteFromDevice(accountId),
      secondIsDanger: true,
      firstLabel: 'Keep on this device',
      first: () => storage.moveDeletedToUnsigned(accountId),
    );
  }
}

/// A question with two answers, the [first] one the main button. The
/// buttons wait while an answer moves the books.
class _QuestionDialog extends StatefulWidget {
  const _QuestionDialog({
    super.key,
    required this.title,
    required this.message,
    required this.firstLabel,
    required this.first,
    required this.secondLabel,
    required this.second,
    this.secondIsDanger = false,
  });

  final String title;
  final String message;
  final String firstLabel;
  final Future<void> Function() first;
  final String secondLabel;
  final Future<void> Function() second;
  final bool secondIsDanger;

  @override
  State<_QuestionDialog> createState() => _QuestionDialogState();
}

class _QuestionDialogState extends State<_QuestionDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _answer(Future<void> Function() answer) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await answer();
      if (mounted) Navigator.of(context).pop();
    } on Object catch (error, stackTrace) {
      AppLogger().e(
        'Answering a question about the libraries failed',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Something went wrong: $error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.message),
            if (_error case final error?) ...[
              const SizedBox(height: 8),
              Text(error, style: TextStyle(color: scheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          style: widget.secondIsDanger
              ? TextButton.styleFrom(foregroundColor: scheme.error)
              : null,
          onPressed: _busy ? null : () => _answer(widget.second),
          child: Text(widget.secondLabel),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _answer(widget.first),
          child: Text(widget.firstLabel),
        ),
      ],
    );
  }
}
