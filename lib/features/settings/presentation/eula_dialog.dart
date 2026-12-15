import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/legal/honyaku_eula.dart';

/// Shows the license agreement on first launch, and again when its terms
/// changed since the user agreed ([honyakuEulaVersion]).
class EulaGate {
  const EulaGate._();

  static const acceptedKey = 'eula_accepted_version';

  /// Shows the agreement unless this version was agreed to. True once the
  /// user has agreed, now or before.
  static Future<bool> showIfNeeded(
    BuildContext context,
    SharedPreferences prefs,
  ) async {
    final accepted = prefs.getInt(acceptedKey) ?? 0;
    if (accepted >= honyakuEulaVersion) return true;
    final agreed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EulaDialog(updated: accepted > 0),
    );
    if (agreed != true) return false;
    await prefs.setInt(acceptedKey, honyakuEulaVersion);
    return true;
  }

  /// Asks on first launch and closes the app when the user declines;
  /// declining deletes nothing.
  static Future<void> atLaunch(
    BuildContext context,
    SharedPreferences prefs,
  ) async {
    if (await showIfNeeded(context, prefs)) return;
    if (kIsWeb) return;
    if (Platform.isAndroid || Platform.isIOS) {
      await SystemNavigator.pop();
    } else {
      exit(0);
    }
  }
}

/// The agreement, with Decline and I Agree; or, read from Settings › About,
/// with a Close button only.
class EulaDialog extends StatelessWidget {
  const EulaDialog({super.key, this.updated = false, this.readOnly = false});

  /// Whether the user agreed to an earlier version.
  final bool updated;
  final bool readOnly;

  static Future<void> read(BuildContext context) => showDialog<void>(
    context: context,
    builder: (_) => const EulaDialog(readOnly: true),
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(updated ? 'Updated License Agreement' : 'License Agreement'),
      content: SizedBox(
        width: 600,
        height: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (updated) ...[
              const Text(
                'The agreement has changed since you accepted it. Agree to '
                'the new version to keep using Honyaku AI. Declining closes '
                'the app and deletes nothing.',
              ),
              const SizedBox(height: 12),
            ],
            Expanded(
              child: SingleChildScrollView(
                child: SelectableText(
                  honyakuEula,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(height: 1.6),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: readOnly
          ? [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ]
          : [
              TextButton(
                key: const Key('eula-decline'),
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Decline'),
              ),
              FilledButton(
                key: const Key('eula-agree'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('I Agree'),
              ),
            ],
    );
  }
}
