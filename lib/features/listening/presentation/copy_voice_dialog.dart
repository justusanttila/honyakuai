import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:read_aloud/read_aloud.dart';

import '../../../core/utils/open_link.dart';
import '../../../core/utils/platform_files.dart';
import '../../../services/app_logger.dart';
import '../data/voice_recorder.dart';
import '../listening_providers.dart';

/// Has the device copy a voice for [model], from someone reading a few lines
/// aloud or from a file. Gives back the voice's id, or null.
class CopyVoiceDialog extends ConsumerStatefulWidget {
  const CopyVoiceDialog({super.key, required this.model});

  final SpeechModel model;

  static Future<String?> show(BuildContext context, SpeechModel model) =>
      showDialog<String>(
        context: context,
        // A touch beside it would lose the recording.
        barrierDismissible: false,
        builder: (_) => CopyVoiceDialog(model: model),
      );

  @override
  ConsumerState<CopyVoiceDialog> createState() => _CopyVoiceDialogState();
}

/// Takes about twelve seconds to read, which is as much as is used. A story
/// with a question and a line of speech, as the voice takes on the manner too.
const _lines =
    'The lamps were already lit. She walked slowly, listening to the river '
    'below. Had someone called her name? No, it was only the wind in the tall '
    'grass. “I should go home,” she said quietly.';

class _CopyVoiceDialogState extends ConsumerState<CopyVoiceDialog> {
  /// It stops by itself then: more isn't used.
  static const _longest = 20;

  final _name = TextEditingController();
  late final VoiceRecorder _recorder = ref.read(voiceRecorderProvider);
  SpeechAudio? _recording;
  String? _source;
  String? _error;
  bool _agreed = false;

  Timer? _clock;
  int _seconds = 0;
  bool get _isRecording => _clock != null;

  /// While the microphone is turned on or off, or a file is opened.
  bool _waits = false;

  bool _copying = false;

  /// How much of what it copies with is downloaded, while it is.
  double? _download;

  @override
  void dispose() {
    if (_isRecording) {
      _clock!.cancel();
      unawaited(_recorder.stop());
    }
    _name.dispose();
    super.dispose();
  }

  Future<void> _record() async {
    setState(() {
      _waits = true;
      _error = null;
    });
    String? error;
    try {
      if (await _recorder.isAllowed()) {
        await _recorder.start();
        if (!mounted) {
          unawaited(_recorder.stop());
          return;
        }
        _seconds = 0;
        _clock = Timer.periodic(const Duration(seconds: 1), (_) {
          setState(() => _seconds++);
          if (_seconds >= _longest) unawaited(_stop());
        });
      } else {
        error =
            'Honyaku may not use the microphone. Allow it in the settings of '
            'this device.';
      }
    } catch (e, st) {
      AppLogger().e('Recording a voice failed', error: e, stackTrace: st);
      error = 'The microphone could not be used: $e';
    }
    if (!mounted) return;
    setState(() {
      _waits = false;
      _error = error;
    });
  }

  Future<void> _stop() async {
    if (!_isRecording) return;
    _clock!.cancel();
    setState(() {
      _clock = null;
      _waits = true;
    });
    SpeechAudio? recording;
    String? error;
    try {
      recording = await _recorder.stop();
    } catch (e, st) {
      AppLogger().e('Recording a voice failed', error: e, stackTrace: st);
      error = 'The recording failed: $e';
    }
    if (!mounted) return;
    setState(() {
      _waits = false;
      _error = error;
      _recording = recording;
      _source = recording == null ? null : 'Recorded $_seconds seconds';
    });
  }

  Future<void> _choose() async {
    setState(() {
      _waits = true;
      _error = null;
    });
    String? path;
    SpeechAudio? recording;
    String? error;
    try {
      path = await pickFileWithExtensions(const ['wav', 'mp3']);
      if (path != null) {
        recording = await readRecording(await File(path).readAsBytes());
      }
    } on WrongFileTypeException {
      error = 'Choose a WAV or MP3 file.';
    } on FormatException {
      error = 'This file can’t be read. Choose another WAV or MP3 file.';
    } catch (e, st) {
      AppLogger().e('Opening a recording failed', error: e, stackTrace: st);
      error = 'The file could not be opened: $e';
    }
    if (!mounted) return;
    setState(() {
      _waits = false;
      _error = error;
      if (recording == null) return;
      _recording = recording;
      _source = p.basename(path!);
    });
  }

  VoiceFilesNotifier get _files =>
      ref.read(voiceFilesProvider(widget.model).notifier);

  Future<void> _copy() async {
    setState(() {
      _copying = true;
      _error = null;
    });
    String? error;
    try {
      final id = await _files.addCopy(
        _name.text.trim(),
        _recording!,
        onDownload: (done) {
          if (mounted) setState(() => _download = done);
        },
      );
      if (mounted) Navigator.pop(context, id);
      return;
    } on DownloadCancelled {
      // What came is kept for the next time.
    } on RecordingTooShort {
      error =
          'There is too little speech in this recording. It takes about ten '
          'seconds, and at least ${shortestToCopy.inSeconds}.';
    } catch (e, st) {
      AppLogger().e('Copying a voice failed', error: e, stackTrace: st);
      error = 'The voice could not be copied: $e';
    }
    if (!mounted) return;
    setState(() {
      _copying = false;
      _download = null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final isBusy = _waits || _copying;
    final download = _download;
    final source = _source;
    return PopScope(
      canPop: !_copying,
      child: AlertDialog(
        title: const Text('Copy a voice'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Read this aloud in a quiet room, the way you want the books '
                'read. The voice takes on the manner too.',
              ),
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_lines, style: theme.textTheme.bodyLarge),
                ),
              ),
              const SizedBox(height: 12),
              if (_isRecording)
                FilledButton.icon(
                  icon: const Icon(Icons.stop),
                  label: Text('Stop ($_seconds s)'),
                  onPressed: _stop,
                )
              else
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.mic),
                      label: Text(source == null ? 'Record' : 'Record again'),
                      onPressed: isBusy ? null : _record,
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.audio_file),
                      label: const Text('Choose a file'),
                      onPressed: isBusy ? null : _choose,
                    ),
                  ],
                ),
              if (source != null && !_isRecording)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          source,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                enabled: !_copying,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  border: OutlineInputBorder(),
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'This is my voice, or its owner agreed to this.',
                ),
                value: _agreed,
                onChanged: _copying
                    ? null
                    : (agreed) => setState(() => _agreed = agreed ?? false),
              ),
              Text(
                'The copy is made on this device. The recording isn’t sent '
                'anywhere, and isn’t kept. The voice syncs with your '
                'library, encrypted. The first time, 40 MB are downloaded '
                'for it.',
                style: quiet,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Kyutai’s terms'),
                  onPressed: () => openInBrowser(
                    context,
                    'https://huggingface.co/kyutai/pocket-tts',
                  ),
                ),
              ),
              if (_copying) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: download),
                const SizedBox(height: 8),
                Text(
                  download == null
                      ? 'Copying the voice…'
                      : 'Downloading, ${(download * 100).floor()}%',
                  style: quiet,
                ),
              ],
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
            onPressed: !_copying
                ? () => Navigator.pop(context)
                : download == null
                ? null
                : _files.cancel,
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed:
                isBusy ||
                    _isRecording ||
                    _recording == null ||
                    !_agreed ||
                    _name.text.trim().isEmpty
                ? null
                : _copy,
            child: const Text('Copy'),
          ),
        ],
      ),
    );
  }
}
