import 'dart:async';

import 'package:encrypted_sync/account/account_keys.dart';
import 'package:encrypted_sync/cloud/cloud_services.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Signs in, or creates the account, with email and password; a new
/// account confirms its address with the emailed code first. True once
/// signed in.
Future<bool> showSignInDialog(BuildContext context, CloudAuth auth) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _SignInDialog(auth),
    ) ??
    false;

enum _Step { signIn, create, confirm, forgot, reset }

class _SignInDialog extends StatefulWidget {
  const _SignInDialog(this.auth);

  final CloudAuth auth;

  @override
  State<_SignInDialog> createState() => _SignInDialogState();
}

class _SignInDialogState extends State<_SignInDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  var _step = _Step.signIn;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  String get _address => _email.text.trim();

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      switch (_step) {
        case _Step.signIn:
          await widget.auth.signIn(email: _address, password: _password.text);
        case _Step.create:
          await widget.auth.signUp(email: _address, password: _password.text);
        case _Step.confirm:
          await widget.auth.confirmEmail(
            email: _address,
            code: _code.text.trim(),
          );
        case _Step.forgot:
          await widget.auth.sendPasswordReset(_address);
          setState(() => _step = _Step.reset);
          return;
        case _Step.reset:
          await widget.auth.resetPassword(
            email: _address,
            code: _code.text.trim(),
            password: _password.text,
          );
      }
      if (mounted) Navigator.pop(context, true);
    } on CloudUnconfirmed {
      if (_step == _Step.signIn) {
        unawaited(widget.auth.resendConfirmation(_address));
      }
      setState(() => _step = _Step.confirm);
    } on CloudException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asksPassword = _step != _Step.confirm && _step != _Step.forgot;
    final asksCode = _step == _Step.confirm || _step == _Step.reset;
    return AlertDialog(
      title: Text(switch (_step) {
        _Step.signIn => 'Sign in',
        _Step.create => 'Create an anttila.dev account',
        _Step.confirm => 'Confirm your email',
        _Step.forgot || _Step.reset => 'Set a new password',
      }),
      content: SizedBox(
        width: 360,
        child: AutofillGroup(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              if (_step == _Step.create)
                const Text(
                  'One account for every anttila.dev app. Each app keeps '
                  'its own keys.',
                ),
              if (_step == _Step.confirm)
                Text('Enter the code we emailed to $_address.'),
              if (_step == _Step.reset)
                Text(
                  'Enter the code we emailed to $_address and a new '
                  'password.',
                ),
              if (!asksCode || _step == _Step.reset)
                TextField(
                  key: const Key('sign-in-email'),
                  controller: _email,
                  enabled: _step != _Step.reset,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    border: OutlineInputBorder(),
                  ),
                ),
              if (asksCode)
                TextField(
                  key: const Key('sign-in-code'),
                  controller: _code,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  decoration: const InputDecoration(
                    labelText: 'Code',
                    border: OutlineInputBorder(),
                  ),
                ),
              if (asksPassword)
                TextField(
                  key: const Key('sign-in-password'),
                  controller: _password,
                  obscureText: true,
                  autofillHints: [
                    _step == _Step.signIn
                        ? AutofillHints.password
                        : AutofillHints.newPassword,
                  ],
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: _step == _Step.signIn
                        ? 'Password'
                        : 'New password',
                  ),
                  onSubmitted: (_) => _busy ? null : _go(),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (_step == _Step.signIn || _step == _Step.create)
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () => setState(() {
                        _step = _step == _Step.signIn
                            ? _Step.create
                            : _Step.signIn;
                        _error = null;
                      }),
                      child: Text(
                        _step == _Step.signIn
                            ? 'Create an account'
                            : 'I have an account',
                      ),
                    ),
                    if (_step == _Step.signIn)
                      TextButton(
                        onPressed: () => setState(() {
                          _step = _Step.forgot;
                          _error = null;
                        }),
                        child: const Text('Forgot password'),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('sign-in-go'),
          onPressed: _busy ? null : _go,
          child: Text(switch (_step) {
            _Step.signIn => 'Sign In',
            _Step.create => 'Create Account',
            _Step.confirm => 'Confirm',
            _Step.forgot => 'Email Me a Code',
            _Step.reset => 'Set Password',
          }),
        ),
      ],
    );
  }
}

/// Unlocks this device with the recovery code. True once unlocked.
Future<bool> showRecoverDialog(BuildContext context, AccountKeys keys) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _CodeDialog(
        title: 'Use your recovery code',
        text: 'The code you saved when you first set up sync.',
        action: 'Unlock',
        check: keys.recover,
        wrong: 'That code doesn\'t open this account.',
      ),
    ) ??
    false;

/// Shows the recovery code made on this device, then asks for it back so
/// it is known to be saved.
Future<void> showRecoveryCodeDialog(
  BuildContext context,
  AccountKeys keys,
) async {
  final code = keys.keptRecoveryCode;
  if (code != null) {
    final next = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Your recovery code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Write it down or keep it in a password manager. With it, a '
              'new device can open your books when no other device is at '
              'hand.',
            ),
            const SizedBox(height: 16),
            SelectableText(
              code,
              key: const Key('recovery-code'),
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontFamily: 'monospace'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: code)),
            child: const Text('Copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I Saved It'),
          ),
        ],
      ),
    );
    if (next != true || !context.mounted) return;
  }
  await showDialog<bool>(
    context: context,
    builder: (_) => _CodeDialog(
      title: 'Confirm your recovery code',
      text: code == null
          ? 'Another device made the code. Type it here to confirm you have '
                'it.'
          : 'Type it back to confirm it was saved.',
      action: 'Confirm',
      check: keys.confirmRecoveryCode,
      wrong: 'That isn\'t the code.',
    ),
  );
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog({
    required this.title,
    required this.text,
    required this.action,
    required this.check,
    required this.wrong,
  });

  final String title;
  final String text;
  final String action;
  final Future<bool> Function(String code) check;
  final String wrong;

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (await widget.check(_code.text.trim())) {
        if (mounted) Navigator.pop(context, true);
      } else {
        setState(() => _error = widget.wrong);
      }
    } on CloudException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Text(widget.text),
        TextField(
          key: const Key('code-field'),
          controller: _code,
          autofocus: true,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            labelText: 'Recovery code',
            errorText: _error,
          ),
          onSubmitted: (_) => _busy ? null : _go(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('code-go'),
        onPressed: _busy ? null : _go,
        child: Text(widget.action),
      ),
    ],
  );
}

/// Compares codes with [request]'s device and lets it in, or turns it away.
Future<void> showApproveDialog(
  BuildContext context,
  AccountKeys keys,
  DeviceKeyRequest request,
) async {
  unawaited(keys.review(request));
  await showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: keys,
      builder: (context, _) {
        // The request as last read: the code needs the value the other
        // device revealed after this dialog opened.
        final current =
            keys.pendingDevices
                .where(
                  (r) =>
                      r.deviceId == request.deviceId &&
                      r.publicKey == request.publicKey,
                )
                .firstOrNull ??
            request;
        final code = keys.reviewCode(current);
        return AlertDialog(
          title: Text('Let ${request.name} in?'),
          content: code == null
              ? Text('Waiting for ${request.name} to show its code…')
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Check that ${request.name} shows this code. Approve '
                      'only if the codes match.',
                    ),
                    const SizedBox(height: 16),
                    ApprovalCodeText(code),
                  ],
                ),
          actions: [
            TextButton(
              onPressed: () async {
                await keys.decline(current);
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Turn Away'),
            ),
            FilledButton(
              onPressed: code == null
                  ? null
                  : () async {
                      await keys.approve(current);
                      if (context.mounted) Navigator.pop(context);
                    },
              child: const Text('Codes Match'),
            ),
          ],
        );
      },
    ),
  );
}

/// The account's devices, with this one marked and the others removable.
Future<void> showDevicesDialog(BuildContext context, AccountKeys keys) =>
    showDialog<void>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: keys,
        builder: (context, _) => AlertDialog(
          title: const Text('Your devices'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (keys.securityCode case final code?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('Security code: $code'),
                  ),
                for (final device in keys.devices)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(device.name),
                    subtitle: Text(
                      device.deviceId == keys.deviceId
                          ? 'This device'
                          : 'Last seen ${device.lastSeenAt.toLocal()}'
                                .split('.')
                                .first,
                    ),
                    trailing: device.deviceId == keys.deviceId
                        ? null
                        : IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => keys.removeDevice(device),
                          ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );

/// A code two devices compare before one lets the other in, large enough
/// to read across a desk.
class ApprovalCodeText extends StatelessWidget {
  const ApprovalCodeText(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    return SelectableText(
      code,
      key: const Key('approval-code'),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.displaySmall?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: 4,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
