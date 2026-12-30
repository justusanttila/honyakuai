part of 'settings_screen.dart';

/// Chooses who writes down speech, the device or a service. Once the device's
/// model is downloaded, or the service has a key, the text fields and the
/// reader's player have a microphone. In beta.
class _SpeakingSection extends ConsumerStatefulWidget {
  const _SpeakingSection();

  @override
  ConsumerState<_SpeakingSection> createState() => _SpeakingSectionState();
}

class _SpeakingSectionState extends ConsumerState<_SpeakingSection> {
  /// Whether another key is being entered in place of the one there is.
  bool _changesKey = false;

  DictationSettingsNotifier get _settings =>
      ref.read(dictationSettingsProvider.notifier);

  @override
  void initState() {
    super.initState();
    // An earlier time may have ended before a model was chosen.
    final service = ref.read(dictationSettingsProvider).service;
    if (service != null) {
      unawaited(Future.microtask(() => _settings.use(service)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(dictationSettingsProvider);
    final service = settings.service;
    final quiet = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return _SectionCard(
      title: 'Speaking (beta)',
      children: [
        Text(
          ref.watch(canDictateProvider)
              ? 'Text fields have a microphone to speak into. While you '
                    'listen to a book, the one on the player asks the AI about '
                    'the page.'
              : 'Speak instead of typing, and ask the AI about the page while '
                    'you listen to a book.',
        ),
        const SizedBox(height: 12),
        SegmentedButton<OnlineDictationService?>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(value: null, label: Text('This device')),
            for (final service in OnlineDictationService.values)
              ButtonSegment(value: service, label: Text(service.label)),
          ],
          selected: {service},
          onSelectionChanged: (chosen) {
            setState(() => _changesKey = false);
            unawaited(_settings.use(chosen.single));
          },
        ),
        const SizedBox(height: 12),
        Text(
          service == null
              ? 'Your voice is turned into text on this device and isn’t sent '
                    'anywhere. It understands English.'
              : 'What you say is sent to ${service.label}, which turns it into '
                    'text, whichever provider translates. You pay for it with '
                    'your own API key.',
          style: quiet,
        ),
        const SizedBox(height: 16),
        if (service == null)
          ..._onDevice()
        else
          ..._online(service, settings, quiet),
      ],
    );
  }

  List<Widget> _onDevice() {
    final files = ref.watch(dictationFilesProvider);
    final notifier = ref.read(dictationFilesProvider.notifier);
    final missing = files.missing ?? dictationModel.bytes;
    return [
      if (files.error case final error?) ...[
        Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 12),
      ],
      if (files.progress case final progress?) ...[
        LinearProgressIndicator(value: progress),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: Text('Downloading, ${(progress * 100).floor()}%')),
            TextButton(onPressed: notifier.cancel, child: const Text('Cancel')),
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
    ];
  }

  List<Widget> _online(
    OnlineDictationService service,
    DictationSettings settings,
    TextStyle quiet,
  ) {
    final key = ref.watch(serviceKeyProvider(service.id));
    if (!key.hasValue) return const [LinearProgressIndicator()];
    if (key.requireValue.isEmpty || _changesKey) {
      return [
        ServiceKeyField(
          key: ValueKey(service),
          label: service.label,
          onSave: (key) async {
            await saveServiceKey(ref, service.id, key);
            if (mounted) setState(() => _changesKey = false);
          },
          onCancel: _changesKey
              ? () => setState(() => _changesKey = false)
              : null,
        ),
      ];
    }
    final models = ref.watch(dictationModelsProvider(service));
    final chosen = settings.model;
    return [
      if (models.hasError && !models.isLoading)
        Row(
          children: [
            Expanded(
              child: Text(
                '${models.error}',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            TextButton(
              onPressed: () {
                ref.invalidate(dictationModelsProvider(service));
                unawaited(_settings.use(service));
              },
              child: const Text('Try again'),
            ),
          ],
        )
      else if (!models.hasValue)
        const LinearProgressIndicator()
      else if (chosen != null)
        ..._models(service, models.requireValue, chosen, quiet)
      else
        Text('${service.label} has no speech models now.', style: quiet),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        key: const Key('settings-speaking-language'),
        isExpanded: true,
        initialValue: settings.language,
        decoration: const InputDecoration(
          labelText: 'Language you speak',
          border: OutlineInputBorder(),
        ),
        items: [
          for (final (code, name) in DictationSettings.languages)
            DropdownMenuItem(value: code, child: Text(name)),
        ],
        onChanged: (language) {
          if (language != null) _settings.speak(language);
        },
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: Text(
              'Your ${service.label} API key is saved.',
              style: quiet,
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _changesKey = true),
            child: const Text('Change'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _models(
    OnlineDictationService service,
    List<OnlineDictationModel> models,
    OnlineDictationModel chosen,
    TextStyle quiet,
  ) {
    final at = models.indexWhere((model) => model.id == chosen.id);
    return [
      VoiceMenu(
        key: const Key('settings-speaking-model'),
        label: 'Model',
        hint: 'Search models',
        entries: models,
        selected: at,
        shown: at < 0 ? chosen.name : models[at].name,
        titleOf: (model) => model.name,
        detailOf: _price,
        onChosen: (model) => _settings.choose(service, model),
      ),
      const SizedBox(height: 6),
      Text(
        at < 0
            ? '${service.label} doesn’t list this model any more. Choose '
                  'another if it stops working.'
            : _price(models[at]),
        style: quiet,
      ),
    ];
  }

  static String _price(OnlineDictationModel model) =>
      switch (model.dollarsPerHour) {
        null => 'Price per hour not known; see its page at the provider',
        0 => 'Free',
        final dollars =>
          '\$${dollars.toStringAsFixed(2)} for an hour of speech',
      };
}
