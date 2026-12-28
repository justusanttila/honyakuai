import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:read_aloud/read_aloud.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/settings_provider.dart';
import '../domain/book_listening.dart';
import '../domain/listening_settings.dart';
import '../domain/word_learning.dart';
import '../listening_providers.dart';
import 'pronunciations_screen.dart';
import 'voice_menu.dart';

const _sample =
    'The rain had stopped by the time she reached the gate. '
    '“You came after all,” he said, and for a moment neither of them moved. '
    'Then, somewhere behind the wall, a bell began to ring.';

/// Chooses who reads, the device or a service, with which voice and how fast,
/// and gets it what it needs: the download or a key. Gives back true when the
/// user asks to start listening, or to go on.
class ListeningSheet extends ConsumerStatefulWidget {
  const ListeningSheet({
    super.key,
    required this.listening,
    required this.names,
  });

  final BookListening listening;

  /// How the names of the book's series are said.
  final Future<WordLearning?> names;

  @override
  ConsumerState<ListeningSheet> createState() => _ListeningSheetState();
}

class _ListeningSheetState extends ConsumerState<ListeningSheet> {
  /// The speed while its slider is dragged.
  double? _speed;

  BookListening get _listening => widget.listening;

  /// The key being typed; the field shows while there is none, or while
  /// another is entered.
  final _key = TextEditingController();
  bool _changesKey = false;

  @override
  void initState() {
    super.initState();
    final service = ref.read(listeningSettingsProvider).service;
    // An earlier time may have ended before a voice was chosen.
    if (service != null) {
      unawaited(ref.read(listeningSettingsProvider.notifier).use(service));
    }
  }

  void _change({String? voice, double? speed}) {
    ref
        .read(listeningSettingsProvider.notifier)
        .update(voice: voice, speed: speed);
    _hearChange();
  }

  /// What was chosen is heard right away, but only if something is being
  /// read.
  void _hearChange() =>
      _listening.isTrying ? unawaited(_try()) : _listening.again();

  Future<void> _use(OnlineSpeechService? service) async {
    setState(() => _changesKey = false);
    _key.clear();
    unawaited(_listening.endSample());
    await ref.read(listeningSettingsProvider.notifier).use(service);
    if (!mounted || !_listening.isOn) return;
    // The book is read on in the old voice until the new one is ready.
    final settings = ref.read(listeningSettingsProvider);
    if (settings.service != service) return;
    final bool ready;
    if (service == null) {
      ready = ref.read(voiceFilesProvider).isReady;
    } else {
      final key = await ref
          .read(settingsServiceProvider)
          .getApiKeyFor(service.id);
      ready = settings.onlineVoice != null && (key ?? '').isNotEmpty;
      if (!mounted || !_listening.isOn) return;
    }
    if (ready) _listening.again();
  }

  Future<void> _saveKey(OnlineSpeechService service) async {
    final key = _key.text.trim();
    if (key.isEmpty) return;
    await saveVoiceKey(ref, service, key);
    if (!mounted) return;
    _key.clear();
    setState(() => _changesKey = false);
    if (ref.read(listeningSettingsProvider).onlineVoice != null) _hearChange();
  }

  Future<void> _try() => _listening.tryVoice(_sample);

  void _goOn() {
    unawaited(_listening.endSample());
    Navigator.pop(context, true);
  }

  @override
  void dispose() {
    // The sample ends with the sheet, once that is gone: the reader below it
    // hears of it.
    unawaited(Future.microtask(_listening.endSample));
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(listeningSettingsProvider);
    final service = settings.service;
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return ListenableBuilder(
      listenable: _listening,
      builder: (context, _) => Padding(
        // The keyboard leaves the key's field in view.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        // Not a ListView: that finds its place again by counting children, and
        // jumps to the end when a line above comes or goes.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text('Listen', style: theme.textTheme.titleMedium),
                  const SizedBox(width: 8),
                  Text('beta', style: quiet),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<OnlineSpeechService?>(
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment(value: null, label: Text('This device')),
                  for (final service in OnlineSpeechService.values)
                    ButtonSegment(value: service, label: Text(service.label)),
                ],
                selected: {service},
                onSelectionChanged: (chosen) => _use(chosen.single),
              ),
              const SizedBox(height: 12),
              Text(
                service == null
                    ? 'A computer voice reads the English translation aloud. It '
                          'runs on this device: the text isn’t sent anywhere, '
                          'and it works offline.'
                    : '${service.label} makes the voice, whichever provider '
                          'translates. The text being read is sent to it, and '
                          'you pay for it with your own API key.',
                style: quiet,
              ),
              const SizedBox(height: 16),
              if (service == null)
                ..._onDevice(settings, theme, quiet)
              else
                ..._online(service, settings, theme, quiet),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _onDevice(
    ListeningSettings settings,
    ThemeData theme,
    TextStyle? quiet,
  ) {
    final files = ref.watch(voiceFilesProvider);
    return [
      if (files.error case final error?)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(error, style: TextStyle(color: theme.colorScheme.error)),
        ),
      if (files.isReady)
        ..._deviceVoices(settings, theme, quiet)
      else
        ..._download(files, quiet),
    ];
  }

  List<Widget> _online(
    OnlineSpeechService service,
    ListeningSettings settings,
    ThemeData theme,
    TextStyle? quiet,
  ) {
    final key = ref.watch(voiceKeyProvider(service));
    if (!key.hasValue) return const [LinearProgressIndicator()];
    if (key.requireValue.isEmpty || _changesKey) return [_keyField(service)];
    final models = ref.watch(onlineModelsProvider(service));
    final chosen = settings.onlineVoice;
    return [
      if (chosen != null) ...[..._start(theme), const SizedBox(height: 20)],
      if (models.hasError && !models.isLoading)
        Row(
          children: [
            Expanded(
              child: Text(
                '${models.error}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
            TextButton(
              onPressed: () {
                ref.invalidate(onlineModelsProvider(service));
                _use(service);
              },
              child: const Text('Try again'),
            ),
          ],
        )
      else if (!models.hasValue)
        const LinearProgressIndicator()
      else if (chosen != null)
        ..._onlineVoice(service, models.requireValue, chosen, quiet)
      else
        Text('${service.label} has no English voices now.', style: quiet),
      if (chosen != null) ...[
        const SizedBox(height: 16),
        ..._speedSlider(settings, theme, quiet, chosen.model.speeds),
      ],
      _afterPause(settings),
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

  Widget _keyField(OnlineSpeechService service) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _key,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: '${service.label} API key',
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.key),
        ),
        onSubmitted: (_) => _saveKey(service),
      ),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (_changesKey)
            TextButton(
              onPressed: () => setState(() => _changesKey = false),
              child: const Text('Cancel'),
            ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => _saveKey(service),
            child: const Text('Save'),
          ),
        ],
      ),
    ],
  );

  List<Widget> _onlineVoice(
    OnlineSpeechService service,
    List<OnlineSpeechModel> models,
    OnlineVoice chosen,
    TextStyle? quiet,
  ) {
    void choose(OnlineSpeechModel model, SpeechVoice voice) {
      ref
          .read(listeningSettingsProvider.notifier)
          .chooseOnline(service, model, voice);
      _hearChange();
    }

    final at = models.indexWhere((model) => model.id == chosen.model.id);
    // The list has the price of today, and the voices.
    final model = at < 0 ? chosen.model : models[at];
    return [
      VoiceMenu(
        key: const Key('listening-model'),
        label: 'Model',
        hint: 'Search models',
        entries: models,
        selected: at,
        shown: model.name,
        titleOf: (model) => model.name,
        detailOf: _price,
        onChosen: (model) => choose(
          model,
          // The same voice, where the other model has it too.
          model.voices.where((v) => v.id == chosen.voice.id).firstOrNull ??
              model.voices.first,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        at < 0
            ? '${service.label} doesn’t list this model any more. Choose '
                  'another if it stops working.'
            : _price(model),
        style: quiet,
      ),
      const SizedBox(height: 16),
      VoiceMenu(
        key: const Key('listening-voice'),
        label: 'Voice',
        hint: 'Search voices',
        entries: model.voices,
        selected: model.voices.indexWhere((v) => v.id == chosen.voice.id),
        shown: chosen.voice.name,
        titleOf: (voice) => voice.name,
        detailOf: (voice) => voice.description,
        onChosen: (voice) => choose(model, voice),
      ),
    ];
  }

  static String _price(OnlineSpeechModel model) =>
      switch (model.dollarsPerHour) {
        null => 'Price per hour not known; see its page at the provider',
        0 => 'Free',
        final dollars =>
          'About \$${dollars.toStringAsFixed(2)} for an hour of listening',
      };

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

  /// The buttons to start or try the voice, and what went wrong with it.
  List<Widget> _start(ThemeData theme) {
    final trying = _listening.isTrying;
    final book = _listening.chapter != null;
    return [
      Row(
        children: [
          if (trying || !_listening.isGoing) ...[
            FilledButton.icon(
              icon: const Icon(Icons.headphones),
              label: Text(book ? 'Go on listening' : 'Start listening'),
              onPressed: _goOn,
            ),
            const SizedBox(width: 12),
          ],
          Flexible(
            child: OutlinedButton.icon(
              icon: Icon(trying ? Icons.stop : Icons.volume_up),
              label: Text(trying ? 'Stop' : 'Try the voice'),
              onPressed: trying ? _listening.endSample : _try,
            ),
          ),
        ],
      ),
      if (_listening.failed)
        if (_listening.message case final message?)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
    ];
  }

  /// [speeds] are those the voice can read at; null means its own pace only.
  List<Widget> _speedSlider(
    ListeningSettings settings,
    ThemeData theme,
    TextStyle? quiet,
    ({double min, double max})? speeds,
  ) {
    if (speeds == null) {
      return [Text('This model reads at its own pace only.', style: quiet)];
    }
    final min = math.max(minListeningSpeed, speeds.min);
    final max = math.min(maxListeningSpeed, speeds.max);
    final speed = (_speed ?? settings.speed).clamp(min, max);
    return [
      Text(
        'Speed: ${speed.toStringAsFixed(1)}',
        style: theme.textTheme.labelLarge,
      ),
      Slider(
        value: speed,
        min: min,
        max: max,
        divisions: ((max - min) * 10).round(),
        label: speed.toStringAsFixed(1),
        onChanged: (value) =>
            setState(() => _speed = (value * 10).round() / 10),
        onChangeEnd: (value) {
          _speed = null;
          _change(speed: (value * 10).round() / 10);
        },
      ),
    ];
  }

  Future<void> _openNames() async {
    final names = await widget.names;
    if (!mounted || names == null) return;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            PronunciationsScreen(listening: _listening, names: names),
      ),
    );
  }

  Widget _afterPause(ListeningSettings settings) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Go back a little after a pause'),
    subtitle: const Text('Starts the sentence again when you go on.'),
    value: settings.goesBack,
    onChanged: ref.read(listeningSettingsProvider.notifier).goBack,
  );

  /// What happens with names the voice doesn't know.
  List<Widget> _unknownWords(
    ListeningSettings settings,
    ThemeData theme,
    TextStyle? quiet,
  ) => [
    Text(
      'Ask the AI how unknown words are said',
      style: theme.textTheme.labelLarge,
    ),
    const SizedBox(height: 8),
    SegmentedButton<bool?>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: null, label: Text('Ask me')),
        ButtonSegment(value: true, label: Text('Automatically')),
        ButtonSegment(value: false, label: Text('Never')),
      ],
      selected: {settings.asksAi},
      onSelectionChanged: (chosen) =>
          ref.read(listeningSettingsProvider.notifier).askAi(chosen.single),
    ),
    const SizedBox(height: 8),
    Text(switch (settings.asksAi) {
      null =>
        'When you start listening to a chapter with names the voice doesn’t '
            'know, it asks you first.',
      true =>
        'Right after a translation is done, and when you listen to a chapter '
            'that was translated earlier. Only the words and a sentence with '
            'each are sent, to the model that translates.',
      false => 'The voice guesses them.',
    }, style: quiet),
    FutureBuilder(
      future: widget.names,
      builder: (context, names) => names.data == null
          ? const SizedBox.shrink()
          : ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.record_voice_over_outlined),
              title: const Text('Pronunciations'),
              subtitle: const Text('Hear and correct the names of this series'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _openNames,
            ),
    ),
  ];

  List<Widget> _deviceVoices(
    ListeningSettings settings,
    ThemeData theme,
    TextStyle? quiet,
  ) {
    final pace = _listening.pace;
    return [
      ..._start(theme),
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
      ..._speedSlider(settings, theme, quiet, (
        min: minListeningSpeed,
        max: maxListeningSpeed,
      )),
      _afterPause(settings),
      const SizedBox(height: 8),
      ..._unknownWords(settings, theme, quiet),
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
