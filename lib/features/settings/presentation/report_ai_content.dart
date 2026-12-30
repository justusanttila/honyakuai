import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../dictation/presentation/dictate_button.dart';
import '../../../core/beta.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../../core/providers/settings_provider.dart';
import '../../report/ai_content_report.dart';

/// Where reports go: the Anttila.dev server, or a fake in tests.
final aiContentReporterProvider = Provider<AiContentReporter>(
  (ref) => AiContentReporter(),
);

/// Report AI content, last in the Provider & Model card: offensive or
/// harmful AI output can be flagged from inside the app, with or without
/// an account.
class ReportAiContentButton extends StatelessWidget {
  const ReportAiContentButton({super.key});

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: OutlinedButton.icon(
      onPressed: () => ReportAiContentDialog.show(context),
      icon: const Icon(Icons.flag_outlined, size: 18),
      label: const Text('Report AI content'),
    ),
  );
}

/// The report form: a reason, the passage the person pastes and what
/// happened. Only that is sent, with the app version, provider and model.
class ReportAiContentDialog extends ConsumerStatefulWidget {
  const ReportAiContentDialog({super.key});

  /// Opens the form; once the report is sent, thanks the person on the
  /// page beneath.
  static Future<void> show(BuildContext context) async {
    final snacks = Snacks.of(context);
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => const ReportAiContentDialog(),
    );
    if (sent == true) snacks.success('Thanks. Your report was sent.');
  }

  @override
  ConsumerState<ReportAiContentDialog> createState() =>
      _ReportAiContentDialogState();
}

class _ReportAiContentDialogState extends ConsumerState<ReportAiContentDialog> {
  final _content = TextEditingController();
  final _note = TextEditingController();
  AiContentReason? _reason;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _content.addListener(_changed);
    _note.addListener(_changed);
  }

  @override
  void dispose() {
    _content.dispose();
    _note.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  bool get _canSend =>
      !_sending &&
      _reason != null &&
      (_content.text.trim().isNotEmpty || _note.text.trim().isNotEmpty);

  Future<void> _send() async {
    final provider = ref.read(currentAiProviderProvider);
    final model = ref.read(selectedModelProvider);
    final reporter = ref.read(aiContentReporterProvider);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      String? version;
      try {
        final info = await PackageInfo.fromPlatform();
        version = describeAppVersion(info);
      } on Object {
        version = null;
      }
      await reporter.send(
        AiContentReport(
          app: 'honyakuai',
          reason: _reason!,
          appVersion: version,
          platform: Platform.operatingSystem,
          provider: provider.id,
          model: model,
          content: _content.text.trim(),
          note: _note.text.trim(),
        ),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AiContentReportException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Report AI content'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<AiContentReason>(
                key: const Key('ai-report-reason'),
                initialValue: _reason,
                decoration: const InputDecoration(
                  labelText: 'What is wrong',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final reason in AiContentReason.values)
                    DropdownMenuItem(value: reason, child: Text(reason.label)),
                ],
                onChanged: _sending
                    ? null
                    : (reason) => setState(() => _reason = reason),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('ai-report-text'),
                controller: _content,
                enabled: !_sending,
                minLines: 3,
                maxLines: 8,
                maxLength: 20000,
                decoration: const InputDecoration(
                  labelText: 'The AI text (optional)',
                  hintText: 'Paste the passage you are reporting',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              WithDictation(
                controller: _note,
                builder: (context, microphone) => TextField(
                  key: const Key('ai-report-note'),
                  controller: _note,
                  enabled: !_sending,
                  minLines: 2,
                  maxLines: 5,
                  maxLength: 4000,
                  decoration: InputDecoration(
                    suffixIcon: microphone,
                    labelText: 'What happened (optional)',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              Text(
                'Only what you enter here is sent to Anttila.dev, with the '
                'app version, AI provider and model. Reports are kept for 90 '
                'days.',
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
          key: const Key('ai-report-send'),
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
