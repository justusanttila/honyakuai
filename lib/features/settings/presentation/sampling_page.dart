import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart';

import '../../../core/providers/settings_provider.dart';

/// How one sampling setting is shown: its range on the slider, the value it
/// starts from when the user turns it on, and what it does.
class _SamplingControl {
  const _SamplingControl({
    required this.param,
    required this.label,
    required this.help,
    required this.min,
    required this.max,
    required this.divisions,
    required this.start,
    this.whole = false,
  });

  final SamplingParam param;
  final String label;
  final String help;
  final double min;
  final double max;
  final int divisions;
  final double start;
  final bool whole;

  String format(num value) =>
      whole ? value.round().toString() : value.toStringAsFixed(2);
}

const _controls = [
  _SamplingControl(
    param: SamplingParam.topP,
    label: 'Top P',
    help:
        'Picks only from the likeliest words that together make up this '
        'share of the chance. Lower is safer, higher more varied.',
    min: 0,
    max: 1,
    divisions: 20,
    start: 0.95,
  ),
  _SamplingControl(
    param: SamplingParam.topK,
    label: 'Top K',
    help: 'Picks only from this many of the likeliest words.',
    min: 1,
    max: 200,
    divisions: 199,
    start: 40,
    whole: true,
  ),
  _SamplingControl(
    param: SamplingParam.minP,
    label: 'Min P',
    help:
        'Leaves out words less likely than this share of the likeliest '
        'one. Keeps high temperatures coherent.',
    min: 0,
    max: 0.5,
    divisions: 50,
    start: 0.05,
  ),
  _SamplingControl(
    param: SamplingParam.repetitionPenalty,
    label: 'Repetition penalty',
    help:
        'Makes words already written less likely. 1.0 is no penalty; '
        'a little above it helps a model that loops.',
    min: 1,
    max: 2,
    divisions: 20,
    start: 1.1,
  ),
  _SamplingControl(
    param: SamplingParam.frequencyPenalty,
    label: 'Frequency penalty',
    help: 'Makes a word less likely the more often it was already used.',
    min: 0,
    max: 2,
    divisions: 20,
    start: 0,
  ),
  _SamplingControl(
    param: SamplingParam.presencePenalty,
    label: 'Presence penalty',
    help:
        'Makes any word already used less likely, nudging toward new '
        'topics.',
    min: 0,
    max: 2,
    divisions: 20,
    start: 0,
  ),
];

/// Whether [backend] honours the temperature setting. Fake AI (no
/// backend) shows it, since it is only for trying the app out.
bool _showsTemperature(ApiBackend? backend) =>
    backend == null || backend.supportsTemperature;

Set<SamplingParam> _paramsOf(ApiBackend? backend) =>
    backend?.samplingParams ?? const {};

Set<ThinkingLevel> _thinkingOf(ApiBackend? backend) =>
    backend?.thinkingLevels ?? const {};

/// One line naming what is set, for the entry that opens [SamplingPage].
/// Empty when the provider chooses everything itself.
String samplingSummary(
  double temperature,
  SamplingSettings sampling,
  ApiBackend? backend,
) {
  final params = _paramsOf(backend);
  final thinking = sampling.thinking;
  return [
    if (_showsTemperature(backend))
      'Temperature ${temperature.toStringAsFixed(2)}',
    for (final control in _controls)
      if (params.contains(control.param) && sampling[control.param] != null)
        '${control.label} ${control.format(sampling[control.param]!)}',
    if (_thinkingOf(backend).contains(thinking))
      'Thinking ${thinking!.label.toLowerCase()}',
  ].join(' · ');
}

/// How much the model thinks before it answers. A level left at Default is
/// not sent.
class ThinkingSetting extends StatelessWidget {
  const ThinkingSetting({
    super.key,
    required this.levels,
    required this.value,
    required this.onChanged,
  });

  final Set<ThinkingLevel> levels;
  final ThinkingLevel? value;
  final ValueChanged<ThinkingLevel?> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Thinking'),
        const SizedBox(height: 8),
        Wrap(
          key: const Key('sampling-thinking'),
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final level in [null, ...levels])
              ChoiceChip(
                label: Text(level?.label ?? 'Default'),
                selected: level == (levels.contains(value) ? value : null),
                onSelected: (_) => onChanged(level),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'How much the model thinks before it answers. Less is faster and '
          'cheaper, more is more careful. Many models already think at High '
          'by default. Not every model takes every level: if one answers '
          'with an error, choose Default.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

/// The sampling settings, showing only what the chosen provider takes.
/// A setting that is off is not sent, so the provider (or a local server)
/// uses its own default; one set for another provider is kept but not sent.
class SamplingPage extends ConsumerStatefulWidget {
  const SamplingPage({super.key});

  @override
  ConsumerState<SamplingPage> createState() => _SamplingPageState();
}

class _SamplingPageState extends ConsumerState<SamplingPage> {
  /// Values being dragged, saved only when the drag ends.
  double? _draftTemperature;
  final _drafts = <SamplingParam, double>{};

  @override
  Widget build(BuildContext context) {
    final provider = ref.watch(currentAiProviderProvider);
    final backend = provider.backend;
    final sampling = ref.watch(aiSamplingProvider);
    final showsTemperature = _showsTemperature(backend);
    final params = _paramsOf(backend);
    final levels = _thinkingOf(backend);
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );

    final double saved = ref.watch(aiTemperatureProvider);
    final temperature = _draftTemperature ?? saved;
    return Scaffold(
      appBar: AppBar(title: const Text('Sampling')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            children: [
              Text(
                params.isEmpty && !showsTemperature && levels.isEmpty
                    ? '${provider.label} chooses its own sampling for its '
                          'current models, so there is nothing to set here.'
                    : 'Only what ${provider.label} takes is shown. A '
                          'setting that is off is not sent, so the provider '
                          'uses its own default.',
                style: muted,
              ),
              if (levels.isNotEmpty)
                ThinkingSetting(
                  levels: levels,
                  value: sampling.thinking,
                  onChanged: (level) =>
                      ref.read(aiSamplingProvider.notifier).state = sampling
                          .withThinking(level),
                ),
              if (showsTemperature) ...[
                const SizedBox(height: 20),
                Text('Temperature: ${temperature.toStringAsFixed(2)}'),
                Slider(
                  key: const Key('sampling-temperature'),
                  value: temperature.clamp(0.0, 1.0),
                  min: 0,
                  max: 1,
                  divisions: 20,
                  onChanged: (value) =>
                      setState(() => _draftTemperature = value),
                  onChangeEnd: (value) {
                    ref.read(aiTemperatureProvider.notifier).state =
                        double.parse(value.toStringAsFixed(2));
                    setState(() => _draftTemperature = null);
                  },
                ),
                Text(
                  'How freely the model picks its words. Lower is more '
                  'consistent, higher more creative.',
                  style: muted,
                ),
              ],
              for (final control in _controls)
                if (params.contains(control.param))
                  ..._buildControl(control, sampling, muted),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildControl(
    _SamplingControl control,
    SamplingSettings sampling,
    TextStyle? muted,
  ) {
    final stored = sampling[control.param];
    final value = _drafts[control.param] ?? stored?.toDouble();
    void save(double? next) =>
        ref.read(aiSamplingProvider.notifier).state = sampling.withValue(
          control.param,
          next == null
              ? null
              : control.whole
              ? next.round()
              : double.parse(next.toStringAsFixed(2)),
        );
    return [
      const SizedBox(height: 20),
      SwitchListTile(
        key: Key('sampling-${control.param.name}'),
        contentPadding: EdgeInsets.zero,
        title: Text(
          value == null
              ? '${control.label}: default'
              : '${control.label}: ${control.format(value)}',
        ),
        value: value != null,
        onChanged: (on) => save(on ? control.start : null),
      ),
      if (value != null)
        Slider(
          value: value.clamp(control.min, control.max),
          min: control.min,
          max: control.max,
          divisions: control.divisions,
          onChanged: (next) => setState(() => _drafts[control.param] = next),
          onChangeEnd: (next) {
            save(next);
            setState(() => _drafts.remove(control.param));
          },
        ),
      Text(control.help, style: muted),
    ];
  }
}
