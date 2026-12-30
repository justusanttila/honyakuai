part of 'settings_screen.dart';

/// Downloads the model that writes down speech, after which the text fields
/// and the reader's player have a microphone. In beta.
class _SpeakingSection extends ConsumerWidget {
  const _SpeakingSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(dictationFilesProvider);
    final notifier = ref.read(dictationFilesProvider.notifier);
    final colors = Theme.of(context).colorScheme;
    final missing = files.missing ?? dictationModel.bytes;
    return _SectionCard(
      title: 'Speaking (beta)',
      children: [
        Text(
          files.isReady
              ? 'Text fields have a microphone to speak into. While you '
                    'listen to a book, the one on the player asks the AI about '
                    'the page.'
              : 'Speak in English instead of typing, and ask the AI about '
                    'the page while you listen to a book.',
        ),
        const SizedBox(height: 4),
        Text(
          'Your voice is turned into text on this device and isn’t sent '
          'anywhere.',
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        if (files.error case final error?) ...[
          Text(error, style: TextStyle(color: colors.error)),
          const SizedBox(height: 12),
        ],
        if (files.progress case final progress?) ...[
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text('Downloading, ${(progress * 100).floor()}%'),
              ),
              TextButton(
                onPressed: notifier.cancel,
                child: const Text('Cancel'),
              ),
            ],
          ),
        ] else
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: files.isReady
                ? TextButton.icon(
                    key: const Key('settings-speaking-delete'),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete the speech model'),
                    onPressed: notifier.delete,
                  )
                : FilledButton.icon(
                    key: const Key('settings-speaking-download'),
                    icon: const Icon(Icons.download),
                    label: Text(
                      'Download the speech model '
                      '(${(missing / 1e6).round()} MB)',
                    ),
                    onPressed: notifier.download,
                  ),
          ),
      ],
    );
  }
}
