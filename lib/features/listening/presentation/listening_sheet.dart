import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:read_aloud/read_aloud.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../reader/presentation/reader_settings.dart';
import '../domain/book_listening.dart';
import '../../settings/presentation/widgets/service_key_field.dart';
import '../domain/listening_settings.dart';
import '../domain/pronunciations.dart';
import '../listening_providers.dart';
import 'copy_voice_dialog.dart';
import 'listening_bar.dart';
import 'own_voice_dialog.dart';
import 'pronunciations_screen.dart';
import 'voice_menu.dart';
import 'voice_tags.dart';

const _sample =
    'The rain had stopped by the time she reached the gate. '
    '“You came after all,” he said, and for a moment neither of them moved. '
    'Then, somewhere behind the wall, a bell began to ring.';

/// Chooses who reads, the device or a service, with which voice and how fast,
/// and gets it what it needs: the download or a key. While a book is read, the
/// voice's bar is at the bottom here too, to hear each change with.
class ListeningSheet extends ConsumerStatefulWidget {
  const ListeningSheet({
    super.key,
    required this.bookId,
    required this.listening,
    required this.onReady,
    required this.onToggle,
    required this.onPrevious,
    required this.onNext,
  });

  final String bookId;
  final BookListening listening;

  /// The voice that was chosen has all it needs, with none on yet.
  final VoidCallback onReady;

  /// The buttons of the bar, which also turn the reader's page.
  final VoidCallback onToggle;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  ConsumerState<ListeningSheet> createState() => _ListeningSheetState();
}

class _ListeningSheetState extends ConsumerState<ListeningSheet> {
  /// The speed while its slider is dragged.
  double? _speed;

  BookListening get _listening => widget.listening;

  /// The model whose voices on the device are shown. It only reads once they
  /// are downloaded.
  late SpeechModel _shown = ref.read(listeningSettingsProvider).device;

  /// Whether another key is being entered in place of the one there is.
  bool _changesKey = false;

  @override
  void initState() {
    super.initState();
    final service = ref.read(listeningSettingsProvider).service;
    // An earlier time may have ended before a voice was chosen.
    if (service != null) {
      unawaited(
        ref
            .read(listeningSettingsProvider.notifier)
            .use(service)
            .then((_) => _goOver(service)),
      );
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
    unawaited(_listening.endSample());
    await ref.read(listeningSettingsProvider.notifier).use(service);
    await _goOver(service, wasChosen: true);
  }

  /// Goes over to the voice of [service] once that has all it needs. Until
  /// then the book is read on in the old one, if it was on.
  Future<void> _goOver(
    OnlineSpeechService? service, {
    bool wasChosen = false,
  }) async {
    if (!mounted) return;
    final settings = ref.read(listeningSettingsProvider);
    if (settings.service != service) return;
    final bool ready;
    if (service == null) {
      ready = ref.read(voiceFilesProvider(settings.device)).isReady;
    } else {
      final key = await ref
          .read(settingsServiceProvider)
          .getApiKeyFor(service.id);
      ready = settings.onlineVoice != null && (key ?? '').isNotEmpty;
      if (!mounted) return;
    }
    if (!ready) return;
    if (!_listening.isOn) {
      widget.onReady();
    } else if (wasChosen) {
      _listening.again();
    }
  }

  /// Shows the voices of [model], and reads with them once they are there: at
  /// once, or after their download. Until then the old ones read on.
  void _look(SpeechModel model) {
    setState(() => _shown = model);
    unawaited(_useShown());
  }

  Future<void> _useShown() async {
    final model = _shown;
    final files = ref.read(voiceFilesProvider(model).notifier);
    final ready = (await files.look()).isReady;
    if (!mounted || !ready || model.id != _shown.id) return;
    if (ref.read(listeningSettingsProvider).device.id == model.id) return;
    ref.read(listeningSettingsProvider.notifier).useOnDevice(model);
    if (_listening.isTrying) return _hearChange();
    await _goOver(null, wasChosen: true);
  }

  Future<void> _saveKey(OnlineSpeechService service, String key) async {
    await saveServiceKey(ref, service.id, key);
    if (!mounted) return;
    setState(() => _changesKey = false);
    if (_listening.isTrying) return _hearChange();
    await _goOver(service, wasChosen: true);
  }

  Future<void> _addVoice() async {
    final copies = _shown.copiesVoices;
    if (copies) {
      // The microphone would hear it.
      await _listening.endSample();
      _listening.pause();
      if (!mounted) return;
    }
    final id = copies
        ? await CopyVoiceDialog.show(context, _shown)
        : await OwnVoiceDialog.show(context);
    if (id != null && mounted) _change(voice: id);
  }

  Future<void> _removeVoice(SpeechVoice voice) async {
    final model = _shown;
    final isEverywhere = ref
        .read(listeningSettingsProvider)
        .libraryVoices
        .contains(voice.id);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${voice.name}?'),
        content: Text(
          model.copiesVoices
              ? isEverywhere
                    ? 'It is deleted from all your devices that sync. To have '
                          'it again, you need a new recording.'
                    : 'It is deleted from this device. To have it again, you '
                          'need a new recording.'
              : 'Its file is deleted from this device. You can add it again '
                    'from Gradium Studio.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await ref.read(voiceFilesProvider(model).notifier).removeVoice(voice.id);
    if (mounted) _hearChange();
  }

  Widget _voiceMenu(
    ListeningSettings settings,
    List<SpeechVoice> voices,
    SpeechVoice chosen,
    ValueChanged<SpeechVoice> onChosen,
  ) {
    final sorted = byName(voices);
    final favorites = ref.watch(favoriteVoicesProvider);
    return VoiceMenu<SpeechVoice>(
      key: const Key('listening-voice'),
      label: 'Voice',
      hint: 'Search voices',
      entries: sorted,
      selected: sorted.indexWhere((voice) => voice.id == chosen.id),
      shown: chosen.name,
      titleOf: (voice) => voice.name,
      detailOf: (voice) => voice.description,
      tags: [
        for (final tag in VoiceTag.values)
          (label: tag.label, group: tag.group, isOf: tag.isOf),
      ],
      filter: ref.watch(voiceFilterProvider),
      favorites: (
        has: (voice) => favorites.contains(voice.id),
        onChanged: (voice, favorite) => ref
            .read(listeningSettingsProvider.notifier)
            .favor(voice.id, favorite: favorite),
      ),
      onChosen: onChosen,
    );
  }

  Future<void> _try() => _listening.tryVoice(_sample);

  /// The bar's buttons are about the book, so a sample ends first.
  VoidCallback _withBook(VoidCallback action) => () {
    unawaited(_listening.endSample());
    action();
  };

  Future<void> _showWords() async {
    final words = await Pronunciations.ofBook(
      ref.read(databaseProvider),
      widget.bookId,
      voice: ref.read(listeningSettingsProvider).ownWords,
    );
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            PronunciationsScreen(words: words, listening: _listening),
      ),
    );
  }

  Widget get _words => ListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Pronunciations'),
    subtitle: const Text('Names and words that you spelled out.'),
    trailing: const Icon(Icons.chevron_right),
    onTap: _showWords,
  );

  Widget _bar(ThemeData theme) => Padding(
    padding: EdgeInsets.fromLTRB(
      12,
      0,
      12,
      8 + MediaQuery.paddingOf(context).bottom,
    ),
    child: ListeningBar(
      listening: _listening,
      colors: ReaderColors.ofApp(theme),
      onToggle: _withBook(widget.onToggle),
      onPrevious: _withBook(widget.onPrevious),
      onNext: _withBook(widget.onNext),
      onSettings: () => Navigator.pop(context),
    ),
  );

  @override
  void dispose() {
    // The sample ends with the sheet, once that is gone: the reader below it
    // hears of it.
    unawaited(Future.microtask(_listening.endSample));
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
        child: Column(
          children: [
            Expanded(
              // Not a ListView: that finds its place again by counting children, and
              // jumps to the end when a line above comes or goes.
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Listen', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 12),
                    SegmentedButton<OnlineSpeechService?>(
                      showSelectedIcon: false,
                      segments: [
                        const ButtonSegment(
                          value: null,
                          label: Text('This device'),
                        ),
                        for (final service in OnlineSpeechService.values)
                          ButtonSegment(
                            value: service,
                            label: Text(service.label),
                          ),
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
            if (_hasBook) _bar(theme),
          ],
        ),
      ),
    );
  }

  List<Widget> _onDevice(
    ListeningSettings settings,
    ThemeData theme,
    TextStyle? quiet,
  ) {
    final files = ref.watch(voiceFilesProvider(_shown));
    final models = deviceSpeechModels;
    return [
      if (models.length > 1) ...[
        SegmentedButton<String>(
          key: const Key('listening-device-model'),
          showSelectedIcon: false,
          segments: [
            for (final model in models)
              ButtonSegment(
                value: model.id,
                label: Text(deviceModelName(model)),
              ),
          ],
          selected: {_shown.id},
          onSelectionChanged: (chosen) =>
              _look(models.firstWhere((model) => model.id == chosen.single)),
        ),
        if (_shown.id == SpeechModel.pocket.id)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Beta. Voices by Kyutai. They need a faster device than '
              'Phonon’s, and read at their own pace only.',
              style: quiet,
            ),
          ),
        const SizedBox(height: 16),
      ],
      if (files.error case final error?)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(error, style: TextStyle(color: theme.colorScheme.error)),
        ),
      // The one that reads changes a moment after the files are found.
      if (files.isReady && settings.device.id == _shown.id)
        ..._deviceVoices(settings, theme, quiet)
      else if (!files.isReady)
        ..._download(files, quiet),
    ];
  }

  List<Widget> _online(
    OnlineSpeechService service,
    ListeningSettings settings,
    ThemeData theme,
    TextStyle? quiet,
  ) {
    final key = ref.watch(serviceKeyProvider(service.id));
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
        ..._onlineVoice(service, models.requireValue, chosen, settings, quiet)
      else
        Text('${service.label} has no English voices now.', style: quiet),
      if (chosen != null) ...[
        const SizedBox(height: 16),
        ..._speedSlider(settings, theme, quiet, chosen.model.speeds),
      ],
      _afterPause(settings),
      _words,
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

  Widget _keyField(OnlineSpeechService service) => ServiceKeyField(
    key: ValueKey(service),
    label: service.label,
    onSave: (key) => _saveKey(service, key),
    onCancel: _changesKey ? () => setState(() => _changesKey = false) : null,
  );

  List<Widget> _onlineVoice(
    OnlineSpeechService service,
    List<OnlineSpeechModel> models,
    OnlineVoice chosen,
    ListeningSettings settings,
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
      _voiceMenu(
        settings,
        model.voices,
        chosen.voice,
        (voice) => choose(model, voice),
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
    final notifier = ref.read(voiceFilesProvider(_shown).notifier);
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

  /// Whether a book is being read, or waits.
  bool get _hasBook => _listening.isOn && _listening.chapter != null;

  /// The button to try the voice, and what went wrong with it.
  List<Widget> _start(ThemeData theme) {
    final trying = _listening.isTrying;
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          icon: Icon(trying ? Icons.stop : Icons.volume_up),
          label: Text(trying ? 'Stop' : 'Try the voice'),
          onPressed: trying ? _listening.endSample : _try,
        ),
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
    // In tenths, as the slider goes.
    final min = (math.max(minListeningSpeed, speeds.min) * 10).ceil() / 10;
    final max = (math.min(maxListeningSpeed, speeds.max) * 10).floor() / 10;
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

  Widget _afterPause(ListeningSettings settings) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: const Text('Go back a little after a pause'),
    subtitle: const Text('Starts the sentence again when you go on.'),
    value: settings.goesBack,
    onChanged: ref.read(listeningSettingsProvider.notifier).goBack,
  );

  List<Widget> _deviceVoices(
    ListeningSettings settings,
    ThemeData theme,
    TextStyle? quiet,
  ) {
    final pace = _listening.pace;
    final voice = settings.deviceVoices.firstWhere(
      (voice) => voice.id == settings.voice,
    );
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
      const SizedBox(height: 20),
      _voiceMenu(
        settings,
        settings.deviceVoices,
        voice,
        (voice) => _change(voice: voice.id),
      ),
      if (settings.device.id == deviceSpeechModel.id ||
          settings.device.copiesVoices)
        Wrap(
          children: [
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: Text(
                settings.device.copiesVoices
                    ? 'Copy a voice'
                    : 'Add your own voice',
              ),
              onPressed: _addVoice,
            ),
            if (settings.addedVoices.contains(voice))
              TextButton.icon(
                icon: const Icon(Icons.delete_outline),
                label: Text('Remove ${voice.name}'),
                onPressed: () => _removeVoice(voice),
              ),
          ],
        ),
      if (settings.device.copiesVoices)
        if (ref.watch(arrivingVoiceProvider) case final name?)
          Text('Getting $name ready…', style: quiet),
      const SizedBox(height: 8),
      if (settings.device.hasSpeed)
        ..._speedSlider(settings, theme, quiet, (
          min: settings.device.slowest,
          max: settings.device.fastest,
        )),
      _afterPause(settings),
      _words,
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.delete_outline),
          label: const Text('Delete the voices from this device'),
          onPressed: () async {
            // Windows doesn't delete files that are in use.
            await _listening.release();
            await ref.read(voiceFilesProvider(_shown).notifier).delete();
          },
        ),
      ),
    ];
  }
}
