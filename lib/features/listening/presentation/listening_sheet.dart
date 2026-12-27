import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_speech/local_speech.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/book_listening.dart';
import '../domain/listening_settings.dart';
import '../listening_providers.dart';

const _sample =
    'The rain had stopped by the time she reached the gate. '
    '“You came after all,” he said, and for a moment neither of them moved. '
    'Then, somewhere behind the wall, a bell began to ring.';

/// Downloads the voices, and picks the one that reads and its speed. Gives
/// back true when the user asks to start listening.
class ListeningSheet extends ConsumerStatefulWidget {
  const ListeningSheet({super.key, required this.listening});

  final BookListening listening;

  @override
  ConsumerState<ListeningSheet> createState() => _ListeningSheetState();
}

class _ListeningSheetState extends ConsumerState<ListeningSheet> {
  /// The speed while its slider is dragged.
  double? _speed;

  /// Whether a voice is being tried, rather than the book read.
  bool _trying = false;

  BookListening get _listening => widget.listening;

  void _change({String? voice, double? speed}) {
    ref
        .read(listeningSettingsProvider.notifier)
        .update(voice: voice, speed: speed);
    // Heard right away.
    if (!_listening.isOn) return;
    if (_trying) {
      _try();
    } else {
      _listening.again();
    }
  }

  Future<void> _try() async {
    setState(() => _trying = true);
    await _listening.tryVoice(_sample);
  }

  @override
  void dispose() {
    // The sample ends with the sheet.
    if (_trying) _listening.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(voiceFilesProvider);
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ListenableBuilder(
      listenable: _listening,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Row(
            children: [
              Text('Listen', style: theme.textTheme.titleMedium),
              const SizedBox(width: 8),
              Text('beta', style: quiet),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'A computer voice reads the English translation aloud. It runs on '
            'this device: the text isn’t sent anywhere, and it works offline.',
            style: quiet,
          ),
          const SizedBox(height: 16),
          if (files.error case final error?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                error,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (files.isReady)
            ..._voices(theme, quiet)
          else
            ..._download(files, quiet),
        ],
      ),
    );
  }

  List<Widget> _download(VoiceFiles files, TextStyle? quiet) {
    final notifier = ref.read(voiceFilesProvider.notifier);
    if (files.progress case final progress?) {
      return [
        LinearProgressIndicator(value: progress),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                'Downloading the voices, ${(progress * 100).floor()}%',
                style: quiet,
              ),
            ),
            TextButton(onPressed: notifier.cancel, child: const Text('Cancel')),
          ],
        ),
      ];
    }
    final missing = files.missing;
    return [
      FilledButton.icon(
        icon: const Icon(Icons.download),
        label: Text(
          missing == null
              ? 'Download the voices'
              : 'Download the voices (${(missing / 1e6).round()} MB)',
        ),
        onPressed: notifier.download,
      ),
      const SizedBox(height: 8),
      Text('Needed once. They can be deleted here again.', style: quiet),
    ];
  }

  List<Widget> _voices(ThemeData theme, TextStyle? quiet) {
    final settings = ref.watch(listeningSettingsProvider);
    final speed = _speed ?? settings.speed;
    final trying = _trying && _listening.isOn;
    final pace = _listening.pace;
    return [
      Row(
        children: [
          if (!_listening.isOn || _trying) ...[
            FilledButton.icon(
              icon: const Icon(Icons.headphones),
              label: const Text('Start listening'),
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: OutlinedButton.icon(
                icon: Icon(trying ? Icons.stop : Icons.volume_up),
                label: Text(trying ? 'Stop' : 'Try the voice'),
                onPressed: trying ? _listening.stop : _try,
              ),
            ),
          ],
        ],
      ),
      if (_trying && _listening.message != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            _listening.message!,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ),
      if (pace != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '${ListeningPace.of(pace).label}: it makes speech '
            '${pace.toStringAsFixed(1)} times as fast as it is heard.',
            style: quiet,
          ),
        ),
      const SizedBox(height: 16),
      Text(
        'Speed: ${speed.toStringAsFixed(1)}',
        style: theme.textTheme.labelLarge,
      ),
      Slider(
        value: speed,
        min: minListeningSpeed,
        max: maxListeningSpeed,
        divisions: ((maxListeningSpeed - minListeningSpeed) * 10).round(),
        label: speed.toStringAsFixed(1),
        onChanged: (value) =>
            setState(() => _speed = (value * 10).round() / 10),
        onChangeEnd: (value) {
          _speed = null;
          _change(speed: (value * 10).round() / 10);
        },
      ),
      RadioGroup<String>(
        groupValue: settings.voice,
        onChanged: (voice) => _change(voice: voice),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (accent, title) in const [
              (EnglishAccent.american, 'American voices'),
              (EnglishAccent.british, 'British voices'),
            ]) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(title, style: theme.textTheme.labelLarge),
              ),
              for (final voice in SpeechModel.kokoro.voices)
                if (voice.accent == accent)
                  RadioListTile(
                    contentPadding: EdgeInsets.zero,
                    value: voice.id,
                    title: Text(voice.name),
                    subtitle: voice.description == null
                        ? null
                        : Text(voice.description!),
                  ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.delete_outline),
          label: const Text('Delete the voices from this device'),
          onPressed: () async {
            // Windows doesn't delete files that are in use.
            await _listening.release();
            await ref.read(voiceFilesProvider.notifier).delete();
          },
        ),
      ),
    ];
  }
}
