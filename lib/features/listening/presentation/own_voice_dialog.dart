import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../core/utils/open_link.dart';
import '../../../core/utils/platform_files.dart';
import '../../../services/app_logger.dart';
import '../domain/listening_settings.dart';
import '../listening_providers.dart';

/// Adds a voice the user made at Gradium, whose voices the device reads with,
/// from the file they give for it. Gives back its id, or null.
class OwnVoiceDialog extends ConsumerStatefulWidget {
  const OwnVoiceDialog({super.key});

  static Future<String?> show(BuildContext context) => showDialog<String>(
    context: context,
    builder: (_) => const OwnVoiceDialog(),
  );

  @override
  ConsumerState<OwnVoiceDialog> createState() => _OwnVoiceDialogState();
}

class _OwnVoiceDialogState extends ConsumerState<OwnVoiceDialog> {
  final _name = TextEditingController();
  String? _file;
  String? _error;
  bool _adding = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    String? path;
    String? error;
    try {
      path = await pickFileWithExtensions(const ['safetensors']);
    } on WrongFileTypeException {
      error = 'A voice’s file ends in .safetensors.';
    } catch (e, st) {
      AppLogger().e('Choosing a voice failed', error: e, stackTrace: st);
      error = 'The file could not be opened: $e';
    }
    if (!mounted || (path == null && error == null)) return;
    setState(() {
      _file = path;
      _error = error;
      if (path != null && _name.text.trim().isEmpty) {
        _name.text = p.basenameWithoutExtension(path);
      }
    });
  }

  Future<void> _add() async {
    setState(() {
      _adding = true;
      _error = null;
    });
    String? error;
    try {
      final id = await ref
          .read(voiceFilesProvider(deviceSpeechModel).notifier)
          .addVoice(_name.text.trim(), await File(_file!).readAsBytes());
      if (mounted) Navigator.pop(context, id);
      return;
    } on FormatException {
      error =
          'This isn’t a voice for Phonon. Choose the file that “Download for '
          'Phonon” gave.';
    } catch (e, st) {
      AppLogger().e('Adding a voice failed', error: e, stackTrace: st);
      error = 'The voice could not be added: $e';
    }
    if (!mounted) return;
    setState(() {
      _adding = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final file = _file;
    return AlertDialog(
      title: const Text('Add your own voice'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              '1. In Gradium Studio, describe a voice or clone one from a '
              'short recording.\n'
              '2. Open the voice’s ⋮ menu there and choose “Download for '
              'Phonon”.\n'
              '3. Choose that file here.',
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text('Open Gradium Studio'),
                onPressed: () =>
                    openInBrowser(context, 'https://studio.gradium.ai'),
              ),
            ),
            Text(
              'Gradium’s own terms and prices apply there. Clone somebody’s '
              'voice only if they agreed to it.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: Icon(file == null ? Icons.audio_file : Icons.check),
              label: Text(
                file == null ? 'Choose the voice’s file' : p.basename(file),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: _adding ? null : _choose,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Name',
                border: OutlineInputBorder(),
                counterText: '',
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _adding || file == null || _name.text.trim().isEmpty
              ? null
              : _add,
          child: const Text('Add'),
        ),
      ],
    );
  }
}
