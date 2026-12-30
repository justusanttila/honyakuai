import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../dictation/presentation/dictate_button.dart';
import '../../../core/beta.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../report/problem_report.dart';

/// Honyaku AI's issue form on GitHub, for a report made in public.
final honyakuaiIssues = Uri.parse(
  'https://github.com/justusanttila/anttila.dev-releases/issues/new'
  '?template=honyakuai.yml',
);

/// Where problem reports go: the Anttila.dev server, or a fake in tests.
final problemReporterProvider = Provider<ProblemReporter>(
  (ref) => ProblemReporter(),
);

/// Report a problem, from About: what kind, what happened and,
/// if the person wants an answer, their email. Works without an account.
/// A link under it opens a public GitHub issue instead.
class ReportProblemDialog extends ConsumerStatefulWidget {
  const ReportProblemDialog({super.key});

  /// Opens the form; once the report is sent, thanks the person on the
  /// page beneath.
  static Future<void> show(BuildContext context) async {
    final snacks = Snacks.of(context);
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => const ReportProblemDialog(),
    );
    if (sent == true) snacks.success('Thanks. Your report was sent.');
  }

  @override
  ConsumerState<ReportProblemDialog> createState() =>
      _ReportProblemDialogState();
}

class _ReportProblemDialogState extends ConsumerState<ReportProblemDialog> {
  static final _emailShape = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  final _message = TextEditingController();
  final _email = TextEditingController();
  ProblemKind _kind = ProblemKind.bug;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _message.addListener(_changed);
    _email.addListener(_changed);
    _readVersion();
  }

  @override
  void dispose() {
    _message.dispose();
    _email.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  bool get _emailOk {
    final email = _email.text.trim();
    return email.isEmpty || _emailShape.hasMatch(email);
  }

  bool get _canSend => !_sending && _message.text.trim().isNotEmpty && _emailOk;

  String? _version;

  Future<void> _readVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _version = describeAppVersion(info);
    } on Object {
      _version = null;
    }
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    final report = ProblemReport(
      app: 'honyakuai',
      kind: _kind,
      message: _message.text.trim(),
      appVersion: _version,
      platform: Platform.operatingSystem,
      email: email.isEmpty ? null : email,
    );
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(problemReporterProvider).send(report);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ProblemReportException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _openIssue() async {
    final version = _version;
    try {
      await launchUrl(
        version == null
            ? honyakuaiIssues
            : honyakuaiIssues.replace(
                queryParameters: {
                  ...honyakuaiIssues.queryParameters,
                  'version': version,
                },
              ),
        mode: LaunchMode.externalApplication,
      );
    } on PlatformException {
      // No browser: nothing more to do.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Report a problem'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<ProblemKind>(
                initialValue: _kind,
                decoration: const InputDecoration(labelText: 'What is it'),
                items: [
                  for (final kind in ProblemKind.values)
                    DropdownMenuItem(value: kind, child: Text(kind.label)),
                ],
                onChanged: _sending
                    ? null
                    : (kind) => setState(() => _kind = kind ?? _kind),
              ),
              const SizedBox(height: 12),
              WithDictation(
                controller: _message,
                builder: (context, microphone) => TextField(
                  controller: _message,
                  enabled: !_sending,
                  minLines: 3,
                  maxLines: 8,
                  maxLength: 4000,
                  decoration: InputDecoration(
                    suffixIcon: microphone,
                    labelText: 'What happened',
                    hintText: 'What you did, what you expected, what you saw',
                    alignLabelWithHint: true,
                  ),
                ),
              ),
              TextField(
                key: const Key('report-problem-email'),
                controller: _email,
                enabled: !_sending,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Your email (optional)',
                  helperText: 'Only if you want an answer',
                  errorText: _emailOk ? null : 'Not an email address',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Only what you enter here is sent to Anttila.dev, with the '
                'app version and platform. Reports are kept for 90 days.',
                style: theme.textTheme.bodySmall,
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _openIssue,
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Open a public issue on GitHub instead'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _canSend ? _send : null,
          child: _sending
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Send report'),
        ),
      ],
    );
  }
}
